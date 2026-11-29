-- Bamboo - DX-OS Open-Core
-- @version 0.5.2
-- @author CTUBamboo
-- @copyright Copyright 2026 Bamboo
-- @license Apache-2.0
-- @see https://github.com/ThanhNLT/CTU_Bamboo, Bamboo project
--
-- Licensed under the Apache License, Version 2.0 (the "License");
-- you may not use this file except in compliance with the License.
-- You may obtain a copy of the License at
--
--     http://www.apache.org/licenses/LICENSE-2.0
--
-- Unless required by applicable law or agreed to in writing, software
-- distributed under the License is distributed on an "AS IS" BASIS,
-- WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
-- See the License for the specific language governing permissions and
-- limitations under the License.


-- Vòng đời dữ liệu Lakehouse (ADR #98): thời hạn lưu theo công ty và bảng, xóa lịch sử thay đổi của một bản ghi theo yêu
-- cầu (ví dụ dữ liệu cá nhân đã xóa ở CSDL giao dịch nhưng còn trong tầng bronze). CSDL chỉ ghi yêu cầu và kiểm quyền;
-- lakehouse-sink (dịch vụ duy nhất được ghi vào Iceberg) thực hiện rồi bỏ snapshot cũ để dữ liệu đã xóa không còn đọc lại
-- được bằng time travel. Role bamboo_lakehouse chỉ đọc thời hạn lưu và đọc, cập nhật trạng thái yêu cầu xóa (grants.sql).

INSERT INTO core.permission (code, description) VALUES
    ('data.lakehouse.manage', 'Quản lý vòng đời dữ liệu Lakehouse: thời hạn lưu, xóa lịch sử của bản ghi theo yêu cầu')
ON CONFLICT (code) DO NOTHING;

CREATE TABLE meta.lakehouse_retention (
    tenant_id   uuid NOT NULL REFERENCES core.tenant,
    table_name  text NOT NULL CHECK (table_name = '*' OR table_name ~ '^(core|mdm|wf|proc|ic|mfg|collab)\.[a-z0-9_]+$'),
    keep_days   int NOT NULL CHECK (keep_days >= 30),
    updated_by  uuid NOT NULL,
    updated_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (tenant_id, table_name),
    FOREIGN KEY (tenant_id, updated_by) REFERENCES core.person (tenant_id, id)
);

CREATE TABLE meta.lakehouse_erasure (
    tenant_id     uuid NOT NULL REFERENCES core.tenant,
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    table_name    text NOT NULL CHECK (table_name ~ '^(core|mdm|wf|proc|ic|mfg|collab)\.[a-z0-9_]+$'),
    record_id     uuid NOT NULL,
    reason        text NOT NULL CHECK (length(btrim(reason)) >= 10),
    requested_by  uuid NOT NULL,
    requested_at  timestamptz NOT NULL DEFAULT now(),
    status        text NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'DONE', 'FAILED')),
    processed_at  timestamptz,
    rows_deleted  int CHECK (rows_deleted >= 0),
    error         text,
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, requested_by) REFERENCES core.person (tenant_id, id)
);
CREATE INDEX ON meta.lakehouse_erasure (status, requested_at) WHERE status = 'PENDING';
CREATE INDEX ON meta.lakehouse_erasure (tenant_id, requested_at DESC);
CREATE INDEX ON meta.lakehouse_erasure (tenant_id, requested_by);

CREATE FUNCTION meta.require_lakehouse_manage(p_tenant uuid, p_actor uuid) RETURNS void
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_root uuid;
BEGIN
    SELECT id INTO v_root FROM core.org_unit
    WHERE tenant_id = p_tenant AND parent_id IS NULL AND valid_period @> now() ORDER BY path LIMIT 1;
    IF v_root IS NULL OR NOT core.has_permission(p_actor, 'data.lakehouse.manage', v_root) THEN
        RAISE EXCEPTION 'Cần quyền data.lakehouse.manage';
    END IF;
END $$;

CREATE FUNCTION meta.lakehouse_table_ok(p_table text) RETURNS boolean
LANGUAGE sql STABLE AS $$
    SELECT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'bms_cdc' AND schemaname || '.' || tablename = p_table)
$$;

-- p_keep_days NULL: bỏ thời hạn riêng (bảng theo mặc định của công ty, hoặc giữ vô thời hạn khi không có '*').
CREATE FUNCTION meta.set_lakehouse_retention(p_tenant uuid, p_actor uuid, p_table text, p_keep_days int)
RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM meta.require_lakehouse_manage(p_tenant, p_actor);
    IF p_table <> '*' AND NOT meta.lakehouse_table_ok(p_table) THEN
        RAISE EXCEPTION 'Bảng % không đưa vào Lakehouse', p_table;
    END IF;
    IF p_keep_days IS NULL THEN
        DELETE FROM meta.lakehouse_retention WHERE tenant_id = p_tenant AND table_name = p_table;
        RETURN;
    END IF;
    IF p_keep_days < 30 THEN
        RAISE EXCEPTION 'Thời hạn lưu tối thiểu 30 ngày';
    END IF;
    INSERT INTO meta.lakehouse_retention (tenant_id, table_name, keep_days, updated_by)
    VALUES (p_tenant, p_table, p_keep_days, p_actor)
    ON CONFLICT (tenant_id, table_name)
    DO UPDATE SET keep_days = EXCLUDED.keep_days, updated_by = EXCLUDED.updated_by, updated_at = now();
END $$;

CREATE FUNCTION meta.request_lakehouse_erasure(p_tenant uuid, p_actor uuid, p_table text, p_record uuid, p_reason text)
RETURNS uuid
LANGUAGE plpgsql AS $$
DECLARE
    v_id uuid;
BEGIN
    PERFORM meta.require_lakehouse_manage(p_tenant, p_actor);
    IF NOT meta.lakehouse_table_ok(p_table) THEN
        RAISE EXCEPTION 'Bảng % không đưa vào Lakehouse', p_table;
    END IF;
    IF length(btrim(coalesce(p_reason, ''))) < 10 THEN
        RAISE EXCEPTION 'Ghi rõ lý do xóa (ít nhất 10 ký tự)';
    END IF;
    INSERT INTO meta.lakehouse_erasure (tenant_id, table_name, record_id, reason, requested_by)
    VALUES (p_tenant, p_table, p_record, btrim(p_reason), p_actor)
    RETURNING id INTO v_id;
    RETURN v_id;
END $$;

CALL audit.enable('meta.lakehouse_retention', 'tenant_id', 'table_name');
CALL audit.enable('meta.lakehouse_erasure');

INSERT INTO core.role_permission (tenant_id, role_id, permission_code)
SELECT ro.tenant_id, ro.id, 'data.lakehouse.manage' FROM core.role ro WHERE ro.code = 'QUAN_TRI_TO_CHUC'
ON CONFLICT DO NOTHING;
