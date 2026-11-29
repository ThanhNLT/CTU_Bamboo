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

import { Tooltip } from "antd";
import { Info } from "lucide-react";

import { cn } from "../../../utils/cn";
import type { Kpi } from "../types";
import { tr, trf } from "../../../i18n";

const TIER: Record<Kpi["freshness"]["tier"], string> = { hot: tr("Nóng"), warm: tr("Ấm"), cold: tr("Lạnh") };

const TONE: Record<"good" | "bad" | "neutral", string> = {
  good: "text-bamboo-700",
  bad: "text-red-600",
  neutral: "text-muted",
};

export const KpiCard = ({ kpi }: { kpi: Kpi }) => {
  const d = kpi.delta;
  return (
    <section
      className="flex min-w-0 flex-col rounded-2xl border border-line bg-surface px-4 py-3.5 shadow-card"
      aria-label={kpi.label}
    >
      <div className="flex items-start justify-between gap-2">
        <h3 className="truncate text-[12px] text-muted">{kpi.label}</h3>
        <Tooltip title={kpi.definition} placement="topRight">
          <button
            type="button"
            aria-label={trf("Định nghĩa: {0}", [kpi.label])}
            className="grid h-5 w-5 shrink-0 place-items-center rounded-ui text-muted hover:bg-black/[0.06] hover:text-ink"
          >
            <Info className="h-3.5 w-3.5" aria-hidden />
          </button>
        </Tooltip>
      </div>
      <div className="mt-1.5 text-[26px] font-semibold leading-none tabular-nums text-ink">{kpi.value}</div>
      {d && (
        <div className="mt-2 flex min-w-0 items-center gap-1 text-[11.5px] text-muted">
          {d.dir === "up" && (
            <span className={cn("text-[10px]", TONE[d.tone])} aria-label={tr("tăng")}>
              ▲
            </span>
          )}
          {d.dir === "down" && (
            <span className={cn("text-[10px]", TONE[d.tone])} aria-label={tr("giảm")}>
              ▼
            </span>
          )}
          {d.dir === "dot" && (
            <span
              className={cn("h-1.5 w-1.5 rounded-ui", d.tone === "bad" ? "bg-red-500" : "bg-bamboo-500")}
              aria-hidden
            />
          )}
          <span className="truncate">{d.text}</span>
        </div>
      )}
      <div className="mt-auto pt-2 text-[11px] text-muted">
        {TIER[kpi.freshness.tier]} · {kpi.freshness.at}
      </div>
    </section>
  );
};
