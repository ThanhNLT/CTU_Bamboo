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

"""Vòng nhận việc tự động của flow-sync chỉ hỏi Flowable cho loại hành động có quy trình dùng tới."""

from app import process_automation


class FakeConn:
    def __init__(self, actions):
        self.actions = actions
        self.commits = 0

    def execute(self, _sql, _params=None):
        return self

    def fetchall(self):
        return [{"action": a} for a in self.actions]

    def commit(self):
        self.commits += 1


class FakeFlowable:
    def __init__(self):
        self.topics = []

    def external_acquire(self, topic, lock=None):
        self.topics.append(topic)
        return []


def test_chua_co_quy_trinh_tu_dong_thi_khong_hoi_flowable():
    flowable = FakeFlowable()
    assert process_automation.handle_jobs(FakeConn([]), flowable) == 0
    assert flowable.topics == [], "trước đây mỗi vòng 2 giây gọi REST nhận việc cho đủ mọi loại hành động"


def test_chi_hoi_loai_hanh_dong_dang_dung():
    conn, flowable = FakeConn(["notify", "http", "khong-co", None]), FakeFlowable()
    assert process_automation.handle_jobs(conn, flowable) == 0
    prefix = process_automation.TOPIC_PREFIX
    assert flowable.topics == [f"{prefix}http", f"{prefix}notify"]
    assert conn.commits == 1, "kết thúc giao dịch đọc, không để kết nối ở trạng thái idle in transaction"
