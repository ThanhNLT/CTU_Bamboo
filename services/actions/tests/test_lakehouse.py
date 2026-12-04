# Bamboo - DX-OS Open-Core
# @version 1.0.1
# @author CTUBamboo
# @copyright Copyright 2026 Bamboo
# @license Apache-2.0
# @see https://github.com/ThanhNLT/CTU_Bamboo, Bamboo project
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

import datetime as dt
import json
import uuid
from urllib.parse import urlparse, urlunparse

import psycopg
import pytest

from app import config
from app import lakehouse_sink as ls
from conftest import TEST_DB_URL, _missing, _reachable, root_settings

pytest.importorskip("pyiceberg")
kafka = pytest.importorskip("kafka")

EVENT = {
    "before": None,
    "after": {"tenant_id": "t-1", "id": "pr-1", "title": "Tụ điện", "total_amount": "300000.00"},
    "source": {
        "connector": "postgresql",
        "db": "bms",
        "schema": "proc",
        "table": "purchase_request",
        "lsn": 123456,
        "txId": 789,
        "ts_ms": 1791165722100,
        "ts_us": 1791165722100088,
    },
    "op": "u",
    "ts_ms": 1791165722200,
}


def test_ten_bang_va_topic():
    assert ls.table_name("bms.proc.purchase_request") == "bronze.proc_purchase_request"
    for topic in ("bms.proc.purchase_request", "bms.core.person", "bms.wf.approval_step"):
        assert ls.TOPIC_PATTERN.match(topic)
    for topic in ("bms.cdc.heartbeat", "__debezium-heartbeat.bms", "bms.audit.log", "khac.proc.x"):
        assert not ls.TOPIC_PATTERN.match(topic), topic


def test_dia_chi_csdl_cho_vong_doi_bo_driver_sqlalchemy():
    # Catalog dùng địa chỉ SQLAlchemy; vòng đời dữ liệu mở bms bằng psycopg, vốn từ chối `postgresql+psycopg://`.
    assert (
        ls.bms_url("postgresql+psycopg://bamboo_lakehouse:pw@db:5432/lakehouse")
        == "postgresql://bamboo_lakehouse:pw@db:5432/bms"
    )
    assert (
        ls.bms_url("postgresql://u:p@h:5432/lakehouse?sslmode=require") == "postgresql://u:p@h:5432/bms?sslmode=require"
    )


def test_su_kien_thanh_dong_bronze():
    now = dt.datetime(2026, 10, 5, tzinfo=dt.UTC)
    row = ls.to_row(0, 41, b'{"id":"pr-1"}', json.dumps(EVENT).encode(), now)
    assert row["op"] == "u" and row["lsn"] == 123456 and row["tx_id"] == 789 and row["tenant_id"] == "t-1"
    assert row["source_ts"] == dt.datetime(2026, 10, 5, 2, 2, 2, 100088, tzinfo=dt.UTC)
    assert row["source_date"] == dt.date(2026, 10, 5) and row["record_key"] == '{"id":"pr-1"}'
    assert json.loads(row["after"])["title"] == "Tụ điện" and row["before"] is None
    assert (row["kafka_partition"], row["kafka_offset"], row["ingested_at"]) == (0, 41, now)
    deleted = ls.to_row(
        0,
        42,
        None,
        json.dumps({**EVENT, "op": "d", "before": {"id": "pr-1", "tenant_id": "t-1"}, "after": None}).encode(),
        now,
    )
    assert (
        deleted["tenant_id"] == "t-1"
        and deleted["after"] is None
        and json.loads(deleted["record_key"]) == {"id": "pr-1"}
    )


def test_bo_snapshot_cu_giu_vi_tri_kafka(tmp_path):
    from pyiceberg.catalog.sql import SqlCatalog

    cat = SqlCatalog("t", uri=f"sqlite:///{tmp_path}/catalog.db", warehouse=f"file://{tmp_path}")
    table = ls.ensure_table(cat, "bronze.proc_purchase_request")
    now = dt.datetime.now(dt.UTC)
    for offset in range(3):
        row = ls.to_row(0, offset, None, json.dumps(EVENT).encode(), now)
        ls.write_batch(table, [row], {0: offset + 1})
    assert len(table.metadata.snapshots) == 3
    assert ls.expire_snapshots(table, now) == 0, "snapshot còn trong hạn giữ"

    assert ls.expire_snapshots(table, now + ls.SNAPSHOT_RETENTION + dt.timedelta(minutes=1)) == 2
    reloaded = cat.load_table("bronze.proc_purchase_request")
    assert len(reloaded.metadata.snapshots) == 1 and ls.committed_offsets(reloaded) == {0: 3}
    assert reloaded.scan().to_arrow().num_rows == 3, "bỏ snapshot không làm mất dòng"


@pytest.fixture(scope="module")
def lake_settings() -> config.Settings:
    settings = root_settings()
    admin = urlparse(TEST_DB_URL)
    with psycopg.connect(urlunparse(admin._replace(path="/postgres")), autocommit=True) as conn:
        conn.execute("DROP DATABASE IF EXISTS lakehouse_test WITH (FORCE)")
        conn.execute("CREATE DATABASE lakehouse_test")
    url = urlunparse(admin._replace(scheme="postgresql+psycopg", path="/lakehouse_test"))
    settings = config.Settings(**{**settings.__dict__, "lakehouse_catalog_url": url})
    try:
        consumer = kafka.KafkaConsumer(**config.kafka_options(settings), request_timeout_ms=10000)
        topics = consumer.topics()
        consumer.close()
    except kafka.errors.KafkaError:
        _missing("Kafka")
    if "bms.proc.purchase_request" not in topics:
        _missing("topic CDC bms.proc.purchase_request")
    if not _reachable(settings.s3_endpoint):
        _missing("SeaweedFS")
    return settings


def _drain(sink: ls.Sink) -> int:
    total = 0
    while n := sink.run_once(wait_seconds=30, stop_when_idle=True):
        total += n
    return total


def test_ghi_bronze_dung_mot_lan(lake_settings):
    warehouse = f"warehouse-test/{uuid.uuid4().hex[:8]}"
    cat = ls.catalog(lake_settings, warehouse)
    sink = ls.Sink(lake_settings, cat=cat)
    assert _drain(sink) > 0
    names = {name for _, name in cat.list_tables("bronze")}
    assert "proc_purchase_request" in names
    assert not {n for n in names if n.startswith(("cdc_", "audit_", "search_"))}, names

    table = cat.load_table("bronze.proc_purchase_request")
    rows = table.scan().to_arrow()
    assert rows.num_rows > 0 and set(rows.column("op").to_pylist()) <= {"r", "c", "u", "d"}
    assert all(json.loads(a)["doc_no"] for a in rows.column("after").to_pylist() if a)
    assert [f.name for f in table.spec().fields] == ["source_date"]

    assert ls.committed_offsets(table) == {0: max(rows.column("kafka_offset").to_pylist()) + 1}
    again = ls.Sink(lake_settings, cat=ls.catalog(lake_settings, warehouse))
    _drain(again)
    after = cat.load_table("bronze.proc_purchase_request").scan().to_arrow()
    pairs = list(
        zip(after.column("kafka_partition").to_pylist(), after.column("kafka_offset").to_pylist(), strict=True)
    )
    assert len(pairs) == len(set(pairs)) and after.num_rows >= rows.num_rows, "không ghi trùng sự kiện"


def _event(tenant: str, record: str, when: dt.datetime, op: str = "u") -> bytes:
    event = json.loads(json.dumps(EVENT))
    event["after"] = {**event["after"], "tenant_id": tenant, "id": record}
    event["op"] = op
    us = int(when.timestamp() * 1_000_000)
    event["source"] = {**event["source"], "ts_us": us, "ts_ms": us // 1000}
    return json.dumps(event).encode()


def _key(record: str) -> bytes:
    return ls.record_key(record).encode()


def _lake(tmp_path):
    from pyiceberg.catalog.sql import SqlCatalog

    cat = SqlCatalog("t", uri=f"sqlite:///{tmp_path}/catalog.db", warehouse=f"file://{tmp_path}")
    return cat, ls.ensure_table(cat, "bronze.proc_purchase_request")


def test_xoa_theo_yeu_cau_va_thoi_han_luu(tmp_path):
    cat, table = _lake(tmp_path)
    now = dt.datetime.now(dt.UTC)
    old = now - dt.timedelta(days=400)
    events = [
        ("t-1", "a", old), ("t-1", "a", now), ("t-1", "b", old), ("t-1", "b", now),
        ("t-2", "a", old), ("t-2", "c", now),
    ]  # fmt: skip
    for offset, (tenant, record, when) in enumerate(events):
        row = ls.to_row(0, offset, _key(record), _event(tenant, record, when), now)
        ls.write_batch(table, [row], {0: offset + 1})
    assert ls.record_key("a") == '{"id":"a"}' and table.scan().to_arrow().num_rows == 6

    assert ls.erase_record(table, "t-1", "a") == 2
    table = cat.load_table("bronze.proc_purchase_request")
    left = table.scan().to_arrow()
    pairs = set(zip(left.column("tenant_id").to_pylist(), left.column("record_key").to_pylist(), strict=True))
    assert ("t-1", '{"id":"a"}') not in pairs and ("t-2", '{"id":"a"}') in pairs, "chỉ xóa bản ghi của công ty yêu cầu"
    assert ls.committed_offsets(table) == {0: 6}, "giữ vị trí Kafka để không đọc lại"
    assert len(table.metadata.snapshots) == 1, "không còn snapshot cũ chứa dữ liệu đã xóa"
    assert ls.erase_record(table, "t-1", "a") == 0, "xóa lần hai không đổi gì"

    assert ls.apply_retention(table, "t-1", 365, now.date()) == 1, "dòng 400 ngày trước của t-1"
    table = cat.load_table("bronze.proc_purchase_request")
    assert table.scan().to_arrow().num_rows == 3 and ls.committed_offsets(table) == {0: 6}
    assert ls.apply_retention(table, "t-2", 500, now.date()) == 0, "còn trong hạn"


def test_vong_doi_doc_yeu_cau_tu_csdl(tmp_path, database):
    cat, table = _lake(tmp_path)
    now = dt.datetime.now(dt.UTC)
    record = str(uuid.uuid4())
    with psycopg.connect(database, autocommit=True) as conn:
        tenant, person = (
            str(x)
            for x in conn.execute(
                "SELECT test.id('TDX'), p.id FROM core.person p WHERE p.tenant_id = test.id('TDX') LIMIT 1"
            ).fetchone()
        )
        for offset, when in enumerate((now - dt.timedelta(days=100), now)):
            row = ls.to_row(0, offset, _key(record), _event(tenant, record, when), now)
            ls.write_batch(table, [row], {0: offset + 1})
        erasure = conn.execute(
            """INSERT INTO meta.lakehouse_erasure (tenant_id, table_name, record_id, reason, requested_by)
               VALUES (%s, 'proc.purchase_request', %s, 'Yêu cầu xóa dữ liệu cá nhân', %s) RETURNING id""",
            (tenant, record, person),
        ).fetchone()[0]
        lifecycle = ls.Lifecycle.__new__(ls.Lifecycle)
        lifecycle.open_table = lambda topic: cat.load_table(ls.table_name(topic))
        assert lifecycle.run_erasures(conn) >= 1
        status, deleted = conn.execute(
            "SELECT status, rows_deleted FROM meta.lakehouse_erasure WHERE id = %s", (erasure,)
        ).fetchone()
        assert (status, deleted) == ("DONE", 2)
        assert cat.load_table("bronze.proc_purchase_request").scan().to_arrow().num_rows == 0

        conn.execute(
            """INSERT INTO meta.lakehouse_retention (tenant_id, table_name, keep_days, updated_by)
               VALUES (%s, '*', 30, %s) ON CONFLICT DO NOTHING""",
            (tenant, person),
        )
        try:
            row = ls.to_row(0, 2, _key(record), _event(tenant, record, now - dt.timedelta(days=60)), now)
            ls.write_batch(cat.load_table("bronze.proc_purchase_request"), [row], {0: 3})
            assert lifecycle.run_retention(conn, ["bms.proc.purchase_request"], now.date()) == 1
        finally:
            conn.execute("DELETE FROM meta.lakehouse_retention WHERE tenant_id = %s", (tenant,))
