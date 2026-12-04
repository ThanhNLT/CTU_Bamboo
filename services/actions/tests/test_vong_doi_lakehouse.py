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

"""Action vòng đời dữ liệu Lakehouse (ADR #98, migration 069): quyền, thời hạn lưu, yêu cầu xóa."""

import uuid

import psycopg
import pytest
from fastapi.testclient import TestClient

from app import config, main
from conftest import SETTINGS, ids

SETUP = """
INSERT INTO core.role (tenant_id, code, name)
SELECT test.id('TDX'), 'DU_LIEU_VD', 'Quản lý vòng đời dữ liệu'
WHERE NOT EXISTS (SELECT 1 FROM core.role WHERE tenant_id = test.id('TDX') AND code = 'DU_LIEU_VD');
INSERT INTO core.role_permission (tenant_id, role_id, permission_code)
SELECT tenant_id, id, 'data.lakehouse.manage' FROM core.role WHERE tenant_id = test.id('TDX') AND code = 'DU_LIEU_VD'
ON CONFLICT DO NOTHING;
INSERT INTO core.role_grant (tenant_id, role_id, position_id, scope)
SELECT test.id('TDX'), r.id, test.id('P_PTGD'), 'TENANT' FROM core.role r
WHERE r.tenant_id = test.id('TDX') AND r.code = 'DU_LIEU_VD'
  AND NOT EXISTS (SELECT 1 FROM core.role_grant g WHERE g.role_id = r.id);
"""


@pytest.fixture(scope="module")
def setup(database):
    with psycopg.connect(database, autocommit=True) as c:
        c.execute(SETUP)
    yield
    with psycopg.connect(database, autocommit=True) as c:
        c.execute("DELETE FROM meta.lakehouse_retention WHERE tenant_id = test.id('TDX')")


@pytest.fixture
def client(database):
    settings = config.Settings(**{**SETTINGS.__dict__, "database_url": database})
    with TestClient(main.create_app(settings)) as c:
        yield c


def call(client, name, args, person, tenant):
    payload = {
        "action": {"name": name},
        "input": args,
        "session_variables": {"x-hasura-role": "user", "x-hasura-user-id": person, "x-hasura-tenant-id": tenant},
    }
    return client.post(f"/actions/{name}", json=payload, headers={"x-actions-secret": SETTINGS.actions_secret})


def test_vong_doi_lakehouse_qua_action(client, conn, setup):
    i = ids(conn, "TDX", "c", "ptgd", "d")
    resp = call(client, "lakehouse_lifecycle", {}, i["c"], i["TDX"])
    assert resp.status_code == 403, "không có quyền thì không thấy vòng đời"

    resp = call(client, "lakehouse_lifecycle", {}, i["ptgd"], i["TDX"])
    assert resp.status_code == 200, resp.text
    data = resp.json()["data"]
    assert "proc.purchase_request" in data["tables"] and "hr.onboarding_request" not in data["tables"]

    resp = call(client, "lakehouse_set_retention", {"table_name": "*", "keep_days": 10}, i["ptgd"], i["TDX"])
    assert resp.status_code == 400 and "30 ngày" in resp.json()["message"]
    resp = call(client, "lakehouse_set_retention", {"table_name": "*", "keep_days": 3650}, i["ptgd"], i["TDX"])
    assert resp.status_code == 200 and resp.json()["data"]["retention"][0]["keep_days"] == 3650

    args = {"table_name": "core.person", "record_id": i["d"], "reason": "Chủ thể dữ liệu yêu cầu xóa"}
    resp = call(client, "lakehouse_request_erasure", {**args, "record_id": "khong-phai-uuid"}, i["ptgd"], i["TDX"])
    assert resp.status_code == 400
    resp = call(client, "lakehouse_request_erasure", args, i["ptgd"], i["TDX"])
    assert resp.status_code == 200, resp.text
    erasure = resp.json()["data"]["erasures"][0]
    assert erasure["status"] == "PENDING" and erasure["record_id"] == i["d"] and uuid.UUID(erasure["id"])
