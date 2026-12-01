# Bamboo - DX-OS Open-Core
# @version 1.0.0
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
import logging
import re
import time

from . import config

log = logging.getLogger("lakehouse_sink")

NAMESPACE = "bronze"
TOPIC_PATTERN = re.compile(r"^bms\.(core|mdm|wf|proc|ic|mfg|collab)\.[a-z0-9_]+$")
OFFSETS_PROPERTY = "kafka.offsets"
MAX_BATCH = 5000
FLUSH_SECONDS = 30.0
TOPIC_REFRESH_SECONDS = 60.0
SNAPSHOT_RETENTION = dt.timedelta(hours=24)
EXPIRE_SECONDS = 3600.0
# Vòng đời dữ liệu (migration 069): yêu cầu xóa xử lý mỗi 2 phút, thời hạn lưu áp dụng mỗi 6 giờ.
ERASURE_SECONDS = 120.0
RETENTION_SECONDS = 6 * 3600.0
# Kafka giữ yêu cầu đọc tới khi có dữ liệu (trả ngay khi có) hoặc hết thời gian này. Mặc định 500 ms làm consumer hỏi
# lại toàn bộ partition hai lần mỗi giây khi nhàn rỗi; dữ liệu vẫn chỉ ghi xuống Iceberg mỗi FLUSH_SECONDS.
FETCH_MAX_WAIT_MS = 5000


def table_name(topic: str) -> str:
    _, schema, table = topic.split(".", 2)
    return f"{NAMESPACE}.{schema}_{table}"


BRONZE_COLUMNS = [
    ("op", "varchar"),
    ("source_ts", "timestamp(6) with time zone"),
    ("source_date", "date"),
    ("lsn", "bigint"),
    ("tx_id", "bigint"),
    ("tenant_id", "varchar"),
    ("record_key", "varchar"),
    ("before", "varchar"),
    ("after", "varchar"),
    ("kafka_partition", "integer"),
    ("kafka_offset", "bigint"),
    ("ingested_at", "timestamp(6) with time zone"),
]


def arrow_schema():
    import pyarrow as pa

    ts = pa.timestamp("us", tz="UTC")
    return pa.schema(
        [
            pa.field("op", pa.string(), nullable=False),
            pa.field("source_ts", ts, nullable=False),
            pa.field("source_date", pa.date32(), nullable=False),
            pa.field("lsn", pa.int64()),
            pa.field("tx_id", pa.int64()),
            pa.field("tenant_id", pa.string()),
            pa.field("record_key", pa.string(), nullable=False),
            pa.field("before", pa.string()),
            pa.field("after", pa.string()),
            pa.field("kafka_partition", pa.int32(), nullable=False),
            pa.field("kafka_offset", pa.int64(), nullable=False),
            pa.field("ingested_at", ts, nullable=False),
        ]
    )


def to_row(partition: int, offset: int, key: bytes | None, value: bytes, now: dt.datetime) -> dict:
    event = json.loads(value)
    source = event.get("source") or {}
    image = event.get("after") or event.get("before") or {}
    ts_us = source.get("ts_us") or (source.get("ts_ms") or event.get("ts_ms")) * 1000
    source_ts = dt.datetime.fromtimestamp(ts_us / 1_000_000, tz=dt.UTC)
    return {
        "op": event["op"],
        "source_ts": source_ts,
        "source_date": source_ts.date(),
        "lsn": source.get("lsn"),
        "tx_id": source.get("txId"),
        "tenant_id": image.get("tenant_id"),
        "record_key": key.decode() if key else json.dumps({"id": image.get("id")}),
        "before": json.dumps(event["before"], ensure_ascii=False) if event.get("before") is not None else None,
        "after": json.dumps(event["after"], ensure_ascii=False) if event.get("after") is not None else None,
        "kafka_partition": partition,
        "kafka_offset": offset,
        "ingested_at": now,
    }


def catalog(settings: config.Settings, warehouse: str = "warehouse"):
    from pyiceberg.catalog.sql import SqlCatalog

    return SqlCatalog(
        "bms",
        uri=settings.lakehouse_catalog_url,
        warehouse=f"s3://{settings.s3_lakehouse_bucket}/{warehouse}",
        **{
            "s3.endpoint": settings.s3_endpoint,
            "s3.access-key-id": settings.s3_lakehouse_access_key,
            "s3.secret-access-key": settings.s3_lakehouse_secret_key,
            "s3.region": settings.s3_region,
            "s3.path-style-access": "true",
        },
    )


def ensure_table(cat, name: str):
    from pyiceberg.exceptions import TableAlreadyExistsError
    from pyiceberg.transforms import IdentityTransform

    cat.create_namespace_if_not_exists(NAMESPACE)
    if cat.table_exists(name):
        return cat.load_table(name)
    try:
        table = cat.create_table(name, schema=arrow_schema(), properties={"format-version": "2"})
    except TableAlreadyExistsError:
        return cat.load_table(name)
    with table.update_spec() as spec:
        spec.add_field("source_date", IdentityTransform(), "source_date")
    log.info("đã tạo bảng %s", name)
    return cat.load_table(name)


def committed_offsets(table) -> dict[int, int]:
    snapshot = table.current_snapshot()
    if snapshot is None or snapshot.summary is None:
        return {}
    raw = snapshot.summary.get(OFFSETS_PROPERTY)
    return {int(p): int(o) for p, o in json.loads(raw).items()} if raw else {}


def expire_snapshots(table, now: dt.datetime) -> int:
    cutoff = now - SNAPSHOT_RETENTION
    current = table.current_snapshot()
    keep = current.snapshot_id if current else None
    old = [s for s in table.metadata.snapshots if s.timestamp_ms < cutoff.timestamp() * 1000 and s.snapshot_id != keep]
    if old:
        table.maintenance.expire_snapshots().older_than(cutoff).commit()
    return len(old)


def purge_history(table) -> None:
    """Bỏ mọi snapshot trừ snapshot hiện tại: dữ liệu vừa xóa không còn đọc lại được bằng time travel."""
    current = table.current_snapshot()
    if current is not None and len(table.metadata.snapshots) > 1:
        table.maintenance.expire_snapshots().older_than(
            dt.datetime.fromtimestamp(current.timestamp_ms / 1000, dt.UTC)
        ).commit()


def delete_rows(table, row_filter) -> int:
    """Xóa các dòng khớp điều kiện, giữ vị trí Kafka đã ghi trong snapshot mới; trả số dòng đã xóa."""
    count = table.scan(row_filter=row_filter, selected_fields=("kafka_offset",)).to_arrow().num_rows
    if count:
        offsets = committed_offsets(table)
        table.delete(
            delete_filter=row_filter,
            snapshot_properties={OFFSETS_PROPERTY: json.dumps({str(p): o for p, o in sorted(offsets.items())})},
        )
    return count


def record_key(record_id: str) -> str:
    """Khóa bản ghi như Debezium ghi (JSON không khoảng trắng, khóa chính `id`)."""
    return json.dumps({"id": record_id}, separators=(",", ":"))


def erase_record(table, tenant_id: str, record_id: str) -> int:
    from pyiceberg.expressions import And, EqualTo

    count = delete_rows(table, And(EqualTo("tenant_id", tenant_id), EqualTo("record_key", record_key(record_id))))
    if count:
        purge_history(table)
    return count


def apply_retention(table, tenant_id: str, keep_days: int, today: dt.date) -> int:
    from pyiceberg.expressions import And, EqualTo, LessThan

    cutoff = today - dt.timedelta(days=keep_days)
    count = delete_rows(table, And(EqualTo("tenant_id", tenant_id), LessThan("source_date", cutoff.isoformat())))
    if count:
        purge_history(table)
    return count


def bms_url(catalog_url: str) -> str:
    """Địa chỉ CSDL nghiệp vụ `bms` với tài khoản của catalog (role bamboo_lakehouse, quyền hẹp ở grants.sql).

    Catalog của pyiceberg dùng địa chỉ SQLAlchemy (`postgresql+psycopg://`); psycopg chỉ nhận `postgresql://`, nên bỏ phần
    driver sau dấu `+` của scheme."""
    from urllib.parse import urlparse, urlunparse

    parts = urlparse(catalog_url)
    return urlunparse(parts._replace(scheme=parts.scheme.split("+", 1)[0], path="/bms"))


class Lifecycle:
    """Thực hiện yêu cầu xóa và thời hạn lưu ghi trong meta.lakehouse_erasure, meta.lakehouse_retention."""

    def __init__(self, settings: config.Settings, open_table):
        self.url = bms_url(settings.lakehouse_catalog_url)
        self.open_table = open_table
        self.last_erasure = 0.0
        self.last_retention = 0.0

    def _table(self, name: str):
        """Bảng bronze của `schema.bảng`; None khi bảng chưa có dữ liệu thay đổi nào."""
        topic = f"bms.{name}"
        if not TOPIC_PATTERN.match(topic):
            return None
        return self.open_table(topic)

    def run_erasures(self, conn) -> int:
        done = 0
        rows = conn.execute(
            """SELECT id, tenant_id, table_name, record_id FROM meta.lakehouse_erasure
               WHERE status = 'PENDING' ORDER BY requested_at LIMIT 20"""
        ).fetchall()
        for erasure_id, tenant_id, name, record_id in rows:
            try:
                table = self._table(name)
                count = erase_record(table, str(tenant_id), str(record_id)) if table is not None else 0
                conn.execute(
                    """UPDATE meta.lakehouse_erasure SET status = 'DONE', processed_at = now(), rows_deleted = %s,
                              error = NULL WHERE id = %s""",
                    (count, erasure_id),
                )
                log.info("đã xóa %s dòng lịch sử của %s trong %s", count, record_id, name)
                done += 1
            except Exception as exc:  # noqa: BLE001
                conn.execute(
                    """UPDATE meta.lakehouse_erasure SET status = 'FAILED', processed_at = now(), error = %s
                       WHERE id = %s""",
                    (str(exc)[:500], erasure_id),
                )
                log.warning("không xóa được %s trong %s: %s", record_id, name, exc)
        return done

    def run_retention(self, conn, topics: list[str], today: dt.date) -> int:
        rules = conn.execute("SELECT tenant_id, table_name, keep_days FROM meta.lakehouse_retention").fetchall()
        default = {str(t): d for t, name, d in rules if name == "*"}
        specific = {(str(t), name): d for t, name, d in rules if name != "*"}
        removed = 0
        tenants = set(default) | {t for t, _ in specific}
        for topic in topics:
            name = topic.split(".", 1)[1]
            for tenant in tenants:
                keep = specific.get((tenant, name), default.get(tenant))
                if keep is None:
                    continue
                try:
                    if n := apply_retention(self.open_table(topic), tenant, keep, today):
                        log.info("bỏ %s dòng quá %s ngày của %s (công ty %s)", n, keep, name, tenant)
                        removed += n
                except Exception as exc:  # noqa: BLE001
                    log.warning("không áp được thời hạn lưu cho %s: %s", name, exc)
        return removed

    def run(self, topics: list[str], force: bool = False) -> None:
        import psycopg

        now = time.monotonic()
        erasure_due = force or now - self.last_erasure > ERASURE_SECONDS
        retention_due = force or now - self.last_retention > RETENTION_SECONDS
        if not (erasure_due or retention_due):
            return
        with psycopg.connect(self.url, autocommit=True) as conn:
            if erasure_due:
                self.run_erasures(conn)
                self.last_erasure = now
            if retention_due:
                self.run_retention(conn, topics, dt.datetime.now(dt.UTC).date())
                self.last_retention = now


def write_batch(table, rows: list[dict], next_offsets: dict[int, int]) -> None:
    import pyarrow as pa

    data = pa.Table.from_pylist(rows, schema=arrow_schema())
    table.append(
        data, snapshot_properties={OFFSETS_PROPERTY: json.dumps({str(p): o for p, o in sorted(next_offsets.items())})}
    )


class Sink:
    def __init__(self, settings: config.Settings, consumer=None, cat=None):
        import kafka

        self.settings = settings
        self.catalog = cat or catalog(settings)
        self.consumer = consumer or kafka.KafkaConsumer(
            **config.kafka_options(settings),
            enable_auto_commit=False,
            group_id=None,
            auto_offset_reset="earliest",
            max_poll_records=MAX_BATCH,
            fetch_max_wait_ms=FETCH_MAX_WAIT_MS,
            consumer_timeout_ms=1000,
        )
        self.tables: dict[str, object] = {}
        self.assigned: set = set()
        self.last_refresh = 0.0
        self.last_expire = time.monotonic()
        self.lifecycle = Lifecycle(settings, self.table)

    def refresh_assignment(self) -> None:
        import kafka

        topics = sorted(t for t in self.consumer.topics() if TOPIC_PATTERN.match(t))
        parts = []
        for topic in topics:
            for p in sorted(self.consumer.partitions_for_topic(topic) or ()):
                parts.append(kafka.TopicPartition(topic, p))
        new = [tp for tp in parts if tp not in self.assigned]
        if new or len(parts) != len(self.assigned):
            self.consumer.assign(parts)
            for tp in parts:
                table = self.table(tp.topic)
                start = committed_offsets(table).get(tp.partition)
                if start is None:
                    self.consumer.seek_to_beginning(tp)
                else:
                    self.consumer.seek(tp, start)
            self.assigned = set(parts)
            log.info("đọc %s topic, %s partition", len(topics), len(parts))
        self.last_refresh = time.monotonic()

    def table(self, topic: str):
        if topic not in self.tables:
            self.tables[topic] = ensure_table(self.catalog, table_name(topic))
        return self.tables[topic]

    def run_once(self, wait_seconds: float = FLUSH_SECONDS, stop_when_idle: bool = False) -> int:
        if time.monotonic() - self.last_refresh > TOPIC_REFRESH_SECONDS or not self.assigned:
            self.refresh_assignment()
        pending: dict[str, list[dict]] = {}
        offsets: dict[str, dict[int, int]] = {}
        deadline = time.monotonic() + wait_seconds
        count = 0
        now = dt.datetime.now(dt.UTC)
        idle = 0
        while count < MAX_BATCH and time.monotonic() < deadline:
            batch = self.consumer.poll(timeout_ms=500, max_records=MAX_BATCH - count)
            if not batch:
                idle += 1
                if stop_when_idle and idle >= 3:
                    break
                continue
            idle = 0
            for tp, records in batch.items():
                for rec in records:
                    offsets.setdefault(tp.topic, {})[tp.partition] = rec.offset + 1
                    if rec.value is None:
                        continue
                    pending.setdefault(tp.topic, []).append(to_row(tp.partition, rec.offset, rec.key, rec.value, now))
                    count += 1
        for topic, rows in pending.items():
            table = self.table(topic)
            write_batch(table, rows, {**committed_offsets(table), **offsets[topic]})
        if count:
            log.info("đã ghi %s thay đổi vào %s bảng", count, len(pending))
        if time.monotonic() - self.last_expire > EXPIRE_SECONDS:
            self.expire()
        try:
            self.lifecycle.run(sorted({tp.topic for tp in self.assigned}))
        except Exception as exc:  # noqa: BLE001
            log.warning("chưa chạy được vòng đời dữ liệu: %s", exc)
        return count

    def expire(self) -> None:
        now = dt.datetime.now(dt.UTC)
        for topic, table in self.tables.items():
            try:
                if n := expire_snapshots(table, now):
                    log.info("bỏ %s snapshot cũ của %s", n, table_name(topic))
            except Exception as exc:  # noqa: BLE001
                log.warning("không bỏ được snapshot cũ của %s: %s", table_name(topic), exc)
        self.last_expire = time.monotonic()


def run_forever(settings: config.Settings) -> None:
    while True:
        try:
            sink = Sink(settings)
            break
        except Exception as exc:  # noqa: BLE001
            log.warning("chờ Kafka/catalog: %s", exc)
            time.sleep(5)
    log.info("lakehouse-sink đang chạy")
    while True:
        try:
            sink.run_once()
        except Exception as exc:  # noqa: BLE001
            log.warning("lakehouse-sink lỗi, thử lại từ vị trí đã ghi: %s", exc)
            sink.assigned = set()
            sink.tables = {}
            time.sleep(10)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(levelname)s %(message)s")
    logging.getLogger("kafka").setLevel(logging.WARNING)
    run_forever(config.load())
