/**
 * Bamboo - DX-OS Open-Core
 * @version 1.0.0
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

import { App, InputNumber, Modal } from "antd";
import { useState } from "react";

import { cn } from "../../../utils/cn";
import { adminSave } from "../../admin/shared/api";
import { usePermissions } from "../../admin/shared/usePermissions";
import type { StorageSegment } from "../types";
import type { DriveUsage } from "../useDriveUsage";
import { formatBytes } from "../utils";
import { tr } from "../../../i18n";

const GB = 1024 ** 3;
const toGb = (bytes: number) => Math.round((bytes / GB) * 10) / 10;

const UsageBar = ({ label, used, quota }: { label: string; used: number; quota: number }) => {
  const percent = Math.min(100, (used / Math.max(quota, 1)) * 100);
  return (
    <div className="mt-3">
      <div className="flex items-baseline justify-between gap-2 text-[12px]">
        <span className="text-body">{label}</span>
        <span className="tabular-nums text-muted">
          {formatBytes(used)} / {formatBytes(quota)}
        </span>
      </div>
      <div
        className="mt-1 h-2 overflow-hidden rounded-ui bg-gray-200/70"
        role="progressbar"
        aria-label={label}
        aria-valuenow={Math.round(percent)}
        aria-valuemin={0}
        aria-valuemax={100}
      >
        <span
          className={cn("block h-full", percent >= 90 ? "bg-red-500" : "bg-bamboo-600")}
          style={{ width: `${percent}%` }}
        />
      </div>
    </div>
  );
};

export const StorageCard = ({
  segments,
  usage,
  onChanged,
}: {
  segments: StorageSegment[];
  usage?: DriveUsage;
  onChanged: () => void;
}) => {
  const { message } = App.useApp();
  const perms = usePermissions();
  const [editing, setEditing] = useState(false);
  const [gb, setGb] = useState<number | null>(null);
  const [userGb, setUserGb] = useState<number | null>(null);
  const visible = segments.reduce((sum, s) => sum + s.bytes, 0);

  const save = async () => {
    try {
      await adminSave("storage_quota", { quota_gb: gb, user_quota_gb: userGb });
      message.success(tr("Đã đổi hạn mức dung lượng."));
      setEditing(false);
      onChanged();
    } catch (e) {
      message.error((e as Error).message);
    }
  };

  return (
    <section className="rounded-2xl border border-line bg-surface p-4 shadow-card" aria-labelledby="storage-title">
      <h2 id="storage-title" className="m-0 text-[14px] font-semibold text-ink">
        {tr("Dung lượng")}
      </h2>

      {usage && (
        <>
          <UsageBar label={tr("Của bạn")} used={usage.userUsedBytes} quota={usage.userQuotaBytes} />
          <UsageBar label={tr("Cả đơn vị")} used={usage.usedBytes} quota={usage.quotaBytes} />
          <p className="m-0 mt-2 text-[12.5px] text-body">
            {tr("Bạn còn tải lên được ")} <b className="tabular-nums">{formatBytes(usage.userAvailableBytes)}</b>
          </p>
        </>
      )}

      <ul className="m-0 mt-3 list-none flex flex-col gap-1.5 p-0">
        {segments.map((s) => (
          <li key={s.key} className="flex items-center gap-2 text-[12px]">
            <span className={cn("h-2 w-2 shrink-0 rounded-ui", s.className)} aria-hidden />
            <span className="flex-1 text-body">{s.label}</span>
            <span className="tabular-nums text-muted">{formatBytes(s.bytes)}</span>
          </li>
        ))}
      </ul>
      <p className="m-0 mt-2 text-[11.5px] text-muted">
        {tr("Theo loại: tệp bạn xem được (")}
        {formatBytes(visible)}).
      </p>

      {usage && perms?.has("core.org.manage") && (
        <button
          type="button"
          className="mt-2 text-[12px] font-semibold text-bamboo-700 underline-offset-2 hover:underline"
          onClick={() => {
            setGb(toGb(usage.quotaBytes));
            setUserGb(toGb(usage.userQuotaBytes));
            setEditing(true);
          }}
        >
          {tr("Đổi hạn mức")}
        </button>
      )}
      <Modal
        open={editing}
        title={tr("Hạn mức dung lượng")}
        okText={tr("Lưu")}
        cancelText={tr("Hủy")}
        onOk={() => void save()}
        onCancel={() => setEditing(false)}
        destroyOnHidden
      >
        <p className="text-[13px] text-body">
          {tr("Tổng dung lượng tệp đính kèm của cả tenant. Vượt hạn mức thì không tải thêm tệp được.")}
        </p>
        <InputNumber
          aria-label={tr("Hạn mức (GB)")}
          min={0.1}
          max={100000}
          step={1}
          value={gb}
          onChange={setGb}
          addonAfter="GB"
          style={{ width: "100%" }}
        />
        <p className="mt-4 text-[13px] text-body">
          {tr("Mỗi tài khoản chỉ được giữ chừng này tệp do chính mình tải lên, kể cả khi đơn vị còn chỗ.")}
        </p>
        <InputNumber
          aria-label={tr("Hạn mức mỗi tài khoản (GB)")}
          min={0.1}
          max={100000}
          step={1}
          value={userGb}
          onChange={setUserGb}
          addonAfter="GB"
          style={{ width: "100%" }}
        />
      </Modal>
    </section>
  );
};
