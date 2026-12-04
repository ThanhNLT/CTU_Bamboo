/**
 * Bamboo - DX-OS Open-Core
 * @version 1.0.1
 * @author CTUBamboo
 * @copyright Copyright 2026 Bamboo
 * @license Apache-2.0
 * @see https://github.com/ThanhNLT/CTU_Bamboo, Bamboo project
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { App, Button, Input, InputNumber, Select, Table, Tag } from "antd";
import { useCallback, useEffect, useState } from "react";

import { request } from "../../../api/client";
import { tr, trf } from "../../../i18n";
import { formatDate } from "../../../utils/format";

type Retention = { table_name: string; keep_days: number; updated_by: string; updated_at: string };
type Erasure = {
  id: string;
  table_name: string;
  record_id: string;
  reason: string;
  status: "PENDING" | "DONE" | "FAILED";
  requested_at: string;
  processed_at: string | null;
  rows_deleted: number | null;
  error: string | null;
  requested_by: string;
};
type Lifecycle = { tables: string[]; retention: Retention[]; erasures: Erasure[] };

const STATUS: Record<Erasure["status"], { label: string; color: string }> = {
  PENDING: { label: tr("Chờ thực hiện"), color: "gold" },
  DONE: { label: tr("Đã xóa"), color: "green" },
  FAILED: { label: tr("Lỗi"), color: "red" },
};

const ALL = "*";

/** Vòng đời dữ liệu Lakehouse: thời hạn lưu theo bảng, xóa lịch sử của bản ghi theo yêu cầu (cần data.lakehouse.manage). */
export const LifecyclePanel = () => {
  const { message } = App.useApp();
  const [data, setData] = useState<Lifecycle | null>(null);
  const [table, setTable] = useState(ALL);
  const [days, setDays] = useState<number | null>(3650);
  const [erase, setErase] = useState({ table: "", record: "", reason: "" });
  const [busy, setBusy] = useState(false);

  const apply = (r: { data: Lifecycle }) => setData(r.data);
  const load = useCallback(
    () =>
      request<{ lakehouse_lifecycle: { data: Lifecycle } }>(`query { lakehouse_lifecycle { data } }`)
        .then((r) => apply(r.lakehouse_lifecycle))
        .catch(() => setData(null)),
    [],
  );
  useEffect(() => void load(), [load]);

  if (!data) return null;

  const run = async (doc: string, vars: Record<string, unknown>, key: string, ok: string) => {
    setBusy(true);
    try {
      const r = await request<Record<string, { data: Lifecycle }>>(doc, vars);
      apply(r[key]);
      message.success(ok);
      return true;
    } catch (e) {
      message.error((e as Error).message);
      return false;
    } finally {
      setBusy(false);
    }
  };

  const saveRetention = (keep: number | null, name = table) =>
    run(
      `mutation SetRetention($t: String!, $d: Int) { lakehouse_set_retention(table_name: $t, keep_days: $d) { data } }`,
      { t: name, d: keep },
      "lakehouse_set_retention",
      keep === null ? tr("Đã bỏ thời hạn lưu riêng") : tr("Đã lưu thời hạn lưu"),
    );

  const requestErasure = async () => {
    const ok = await run(
      `mutation Erase($t: String!, $r: uuid!, $why: String!) {
        lakehouse_request_erasure(table_name: $t, record_id: $r, reason: $why) { data } }`,
      { t: erase.table, r: erase.record.trim(), why: erase.reason },
      "lakehouse_request_erasure",
      tr("Đã ghi yêu cầu xóa; dịch vụ Lakehouse thực hiện trong vài phút"),
    );
    if (ok) setErase({ table: erase.table, record: "", reason: "" });
  };

  const tableOptions = data.tables.map((t) => ({ value: t, label: t }));

  return (
    <section aria-label={tr("Vòng đời dữ liệu")} className="rounded-2xl border border-line bg-surface p-5 shadow-card">
      <h2 className="text-[15px] font-semibold text-ink">{tr("Vòng đời dữ liệu")}</h2>
      <p className="mt-1 text-[12.5px] text-muted">
        {tr(
          "Lịch sử thay đổi trong Lakehouse được xóa khi quá thời hạn lưu, hoặc theo yêu cầu cho một bản ghi (ví dụ dữ liệu cá nhân đã xóa ở hệ thống giao dịch). Bản cũ không còn đọc lại được.",
        )}
      </p>

      <h3 className="mt-5 text-[13.5px] font-semibold text-ink">{tr("Thời hạn lưu")}</h3>
      <div className="mt-2 flex flex-wrap items-center gap-2">
        <Select
          aria-label={tr("Bảng áp dụng")}
          className="w-72"
          showSearch
          value={table}
          onChange={setTable}
          options={[{ value: ALL, label: tr("Mặc định cho mọi bảng") }, ...tableOptions]}
        />
        <InputNumber
          aria-label={tr("Số ngày lưu")}
          min={30}
          value={days}
          onChange={setDays}
          addonAfter={tr("ngày")}
          style={{ width: 192 }}
        />
        <Button type="primary" loading={busy} disabled={!days || days < 30} onClick={() => void saveRetention(days)}>
          {tr("Lưu thời hạn")}
        </Button>
      </div>
      <Table<Retention>
        className="mt-3"
        size="small"
        rowKey="table_name"
        pagination={false}
        dataSource={data.retention}
        locale={{ emptyText: tr("Chưa đặt thời hạn: dữ liệu giữ vô thời hạn") }}
        columns={[
          {
            title: tr("Bảng"),
            dataIndex: "table_name",
            render: (v: string) => (v === ALL ? tr("Mặc định cho mọi bảng") : <span className="font-mono">{v}</span>),
          },
          { title: tr("Giữ"), dataIndex: "keep_days", render: (v: number) => trf("{0} ngày", [v]) },
          { title: tr("Người đặt"), render: (_, r) => `${r.updated_by} · ${formatDate(r.updated_at)}` },
          {
            title: <span className="sr-only">{tr("Thao tác")}</span>,
            align: "right",
            render: (_, r) => (
              <Button size="small" type="text" danger onClick={() => void saveRetention(null, r.table_name)}>
                {tr("Bỏ")}
              </Button>
            ),
          },
        ]}
      />

      <h3 className="mt-6 text-[13.5px] font-semibold text-ink">{tr("Xóa lịch sử của một bản ghi")}</h3>
      <div className="mt-2 grid gap-2 md:grid-cols-[18rem_22rem_1fr_auto]">
        <Select
          aria-label={tr("Bảng của bản ghi")}
          placeholder={tr("Bảng")}
          showSearch
          value={erase.table || undefined}
          onChange={(v) => setErase((e) => ({ ...e, table: v }))}
          options={tableOptions}
        />
        <Input
          aria-label={tr("Mã bản ghi")}
          placeholder={tr("Mã bản ghi (UUID)")}
          value={erase.record}
          onChange={(e) => setErase((x) => ({ ...x, record: e.target.value }))}
        />
        <Input
          aria-label={tr("Lý do xóa")}
          placeholder={tr("Lý do (ít nhất 10 ký tự), ví dụ yêu cầu của chủ thể dữ liệu")}
          value={erase.reason}
          onChange={(e) => setErase((x) => ({ ...x, reason: e.target.value }))}
        />
        <Button
          danger
          loading={busy}
          disabled={!erase.table || !erase.record.trim() || erase.reason.trim().length < 10}
          onClick={() => void requestErasure()}
        >
          {tr("Yêu cầu xóa")}
        </Button>
      </div>
      <Table<Erasure>
        className="mt-3"
        size="small"
        rowKey="id"
        pagination={{ pageSize: 10, hideOnSinglePage: true }}
        dataSource={data.erasures}
        locale={{ emptyText: tr("Chưa có yêu cầu xóa") }}
        scroll={{ x: 820 }}
        columns={[
          {
            title: tr("Bản ghi"),
            render: (_, e) => (
              <span className="font-mono text-[12px]">
                {e.table_name} · {e.record_id}
              </span>
            ),
          },
          { title: tr("Lý do"), dataIndex: "reason" },
          { title: tr("Người yêu cầu"), render: (_, e) => `${e.requested_by} · ${formatDate(e.requested_at)}` },
          {
            title: tr("Trạng thái"),
            render: (_, e) => (
              <Tag color={STATUS[e.status].color} title={e.error ?? undefined}>
                {STATUS[e.status].label}
                {e.status === "DONE" ? trf(" · {0} dòng", [e.rows_deleted ?? 0]) : ""}
              </Tag>
            ),
          },
        ]}
      />
    </section>
  );
};
