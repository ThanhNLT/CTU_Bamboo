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


-- Vòng đời dữ liệu Lakehouse: thời hạn lưu, yêu cầu xóa lịch sử của bản ghi (069).

SELECT test.fixture();

INSERT INTO core.role (tenant_id, code, name) VALUES (test.id('TDX'), 'DU_LIEU', 'Quản lý dữ liệu');
INSERT INTO core.role_permission (tenant_id, role_id, permission_code)
SELECT test.id('TDX'), id, 'data.lakehouse.manage' FROM core.role WHERE code = 'DU_LIEU';
INSERT INTO core.role_grant (tenant_id, role_id, position_id, scope)
SELECT test.id('TDX'), id, test.id('P_TGD'), 'TENANT' FROM core.role WHERE code = 'DU_LIEU';

SELECT test.throws($$ SELECT meta.set_lakehouse_retention(test.id('TDX'), test.id('c'), '*', 365) $$,
                   '%data.lakehouse.manage%', 'cần quyền quản lý vòng đời');
SELECT test.throws($$ SELECT meta.set_lakehouse_retention(test.id('TDX'), test.id('tgd'), '*', 7) $$,
                   '%tối thiểu 30 ngày%', 'thời hạn tối thiểu');
SELECT test.throws($$ SELECT meta.set_lakehouse_retention(test.id('TDX'), test.id('tgd'), 'hr.onboarding_request', 365) $$,
                   '%không đưa vào Lakehouse%', 'bảng ngoài CDC (nhân sự) không có trong Lakehouse');
SELECT meta.set_lakehouse_retention(test.id('TDX'), test.id('tgd'), '*', 3650);
SELECT meta.set_lakehouse_retention(test.id('TDX'), test.id('tgd'), 'proc.purchase_request', 365);
SELECT meta.set_lakehouse_retention(test.id('TDX'), test.id('tgd'), 'proc.purchase_request', 730);
SELECT test.eq((SELECT keep_days FROM meta.lakehouse_retention
                WHERE tenant_id = test.id('TDX') AND table_name = 'proc.purchase_request'), 730, 'ghi đè thời hạn');
SELECT meta.set_lakehouse_retention(test.id('TDX'), test.id('tgd'), 'proc.purchase_request', NULL);
SELECT test.eq((SELECT count(*)::int FROM meta.lakehouse_retention WHERE tenant_id = test.id('TDX')), 1,
               'bỏ thời hạn riêng, còn mặc định của công ty');

SELECT test.throws($$ SELECT meta.request_lakehouse_erasure(test.id('TDX'), test.id('tgd'), 'core.person',
                       gen_random_uuid(), 'ngắn') $$, '%ít nhất 10 ký tự%', 'phải ghi lý do');
SELECT test.throws($$ SELECT meta.request_lakehouse_erasure(test.id('TDX'), test.id('c'), 'core.person',
                       gen_random_uuid(), 'Người lao động yêu cầu xóa') $$, '%data.lakehouse.manage%', 'cần quyền');
SELECT test.put('ER', meta.request_lakehouse_erasure(test.id('TDX'), test.id('tgd'), 'core.person', test.id('d'),
                                                     'Người lao động yêu cầu xóa dữ liệu cá nhân'));
SELECT test.eq((SELECT status FROM meta.lakehouse_erasure WHERE id = test.id('ER')), 'PENDING', 'chờ lakehouse-sink');
SELECT test.eq((SELECT count(*)::int FROM audit.log WHERE table_name = 'meta.lakehouse_erasure'), 1,
               'yêu cầu xóa có nhật ký kiểm toán');
