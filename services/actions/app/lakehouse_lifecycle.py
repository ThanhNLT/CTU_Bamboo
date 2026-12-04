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

"""Vòng đời dữ liệu Lakehouse (ADR #98, migration 069): thời hạn lưu theo công ty và bảng, xóa lịch sử thay đổi của một
bản ghi theo yêu cầu. Action ghi yêu cầu (kiểm quyền trong CSDL); lakehouse-sink thực hiện và cập nhật trạng thái."""

import uuid

import psycopg

from .common import ActionError, Context, bind_session, session_identity


def _me(conn: psycopg.Connection, session: dict) -> tuple[str, str]:
    tenant = session.get("x-hasura-tenant-id")
    person = session_identity(session, tenant)
    bind_session(conn, session)
    return person, tenant


def _can_manage(conn: psycopg.Connection, person: str, tenant: str) -> bool:
    try:
        conn.execute("SAVEPOINT lifecycle_check")
        conn.execute("SELECT meta.require_lakehouse_manage(%s, %s)", (tenant, person))
        conn.execute("RELEASE SAVEPOINT lifecycle_check")
        return True
    except psycopg.errors.RaiseException:
        conn.execute("ROLLBACK TO SAVEPOINT lifecycle_check")
        return False


def _overview(conn: psycopg.Connection, person: str, tenant: str) -> dict:
    if not _can_manage(conn, person, tenant):
        raise ActionError("Cần quyền data.lakehouse.manage", "forbidden", 403)
    tables = [
        r[0]
        for r in conn.execute(
            """SELECT schemaname || '.' || tablename FROM pg_publication_tables WHERE pubname = 'bms_cdc'
               ORDER BY 1"""
        ).fetchall()
    ]
    retention = conn.execute(
        """SELECT r.table_name, r.keep_days, p.full_name, r.updated_at FROM meta.lakehouse_retention r
           JOIN core.person p ON p.id = r.updated_by WHERE r.tenant_id = %s ORDER BY r.table_name""",
        (tenant,),
    ).fetchall()
    erasures = conn.execute(
        """SELECT e.id, e.table_name, e.record_id, e.reason, e.status, e.requested_at, e.processed_at,
                  e.rows_deleted, e.error, p.full_name
           FROM meta.lakehouse_erasure e JOIN core.person p ON p.id = e.requested_by
           WHERE e.tenant_id = %s ORDER BY e.requested_at DESC LIMIT 100""",
        (tenant,),
    ).fetchall()
    return {
        "data": {
            "tables": tables,
            "retention": [
                {"table_name": r[0], "keep_days": r[1], "updated_by": r[2], "updated_at": r[3].isoformat()}
                for r in retention
            ],
            "erasures": [
                {
                    "id": str(e[0]),
                    "table_name": e[1],
                    "record_id": str(e[2]),
                    "reason": e[3],
                    "status": e[4],
                    "requested_at": e[5].isoformat(),
                    "processed_at": e[6].isoformat() if e[6] else None,
                    "rows_deleted": e[7],
                    "error": e[8],
                    "requested_by": e[9],
                }
                for e in erasures
            ],
        }
    }


def lakehouse_lifecycle(conn: psycopg.Connection, session: dict, _args: dict, _ctx: Context) -> dict:
    person, tenant = _me(conn, session)
    return _overview(conn, person, tenant)


def lakehouse_set_retention(conn: psycopg.Connection, session: dict, args: dict, _ctx: Context) -> dict:
    person, tenant = _me(conn, session)
    table = str(args.get("table_name") or "").strip()
    keep = args.get("keep_days")
    if keep is not None and (not isinstance(keep, int) or keep < 30):
        raise ActionError("Thời hạn lưu tối thiểu 30 ngày", "bad-request")
    conn.execute("SELECT meta.set_lakehouse_retention(%s, %s, %s, %s)", (tenant, person, table, keep))
    return _overview(conn, person, tenant)


def lakehouse_request_erasure(conn: psycopg.Connection, session: dict, args: dict, _ctx: Context) -> dict:
    person, tenant = _me(conn, session)
    try:
        record = str(uuid.UUID(str(args.get("record_id") or "")))
    except ValueError as exc:
        raise ActionError("Mã bản ghi phải là UUID", "bad-request") from exc
    conn.execute(
        "SELECT meta.request_lakehouse_erasure(%s, %s, %s, %s, %s)",
        (tenant, person, str(args.get("table_name") or "").strip(), record, args.get("reason") or ""),
    )
    return _overview(conn, person, tenant)


HANDLERS = {
    "lakehouse_lifecycle": lakehouse_lifecycle,
    "lakehouse_set_retention": lakehouse_set_retention,
    "lakehouse_request_erasure": lakehouse_request_erasure,
}
