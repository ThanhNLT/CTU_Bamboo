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

import { useEffect, useMemo, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { Link } from "react-router";
import { Maximize2, Minimize2, Minus, Plus, RotateCcw } from "lucide-react";

import { cn } from "../../../utils/cn";
import type { OpsSite } from "../api";
import { ARCHIPELAGOS, project, VN_HEIGHT, VN_PATH, VN_WIDTH } from "../vietnam";
import { ChartWidget, ChipButton } from "./ChartWidget";
import { tr, trf } from "../../../i18n";
import { listItemHoverClass, listItemSelectedClass } from "../../../components/ui";

/** Status is drawn as the marker's ring; the fill tells sites apart (see SITE_COLORS). */
const STATUS: Record<OpsSite["status"], { label: string; ring: string; text: string }> = {
  ok: { label: tr("Bình thường"), ring: "ring-bamboo-600", text: "text-bamboo-700" },
  warning: { label: tr("Cần chú ý"), ring: "ring-amber-500", text: "text-amber-700" },
  critical: { label: tr("Quá hạn"), ring: "ring-red-500", text: "text-red-700" },
};
/** One fill per site so markers stay distinguishable without text on the map; kept clear of the status hues. */
const SITE_COLORS = [
  "#2a78d6",
  "#8b5cf6",
  "#0d9488",
  "#db2777",
  "#c2410c",
  "#4338ca",
  "#0891b2",
  "#a16207",
  "#475569",
  "#9333ea",
  "#0f766e",
  "#be123c",
];
const HEIGHT = 280;
const PAD = 26;

type Box = { x: number; y: number; w: number; h: number };
/** Zoom level and top-left offset as fractions of the fitted box. */
type Zoom = { k: number; ox: number; oy: number };

const MAX_ZOOM = 8;
const NO_ZOOM: Zoom = { k: 1, ox: 0, oy: 0 };
const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), hi);

/** Zoom by `factor` keeping the point at fraction (fx, fy) of the viewport fixed. */
const zoomAt = (z: Zoom, factor: number, fx: number, fy: number): Zoom => {
  const k = clamp(z.k * factor, 1, MAX_ZOOM);
  if (k === 1) return NO_ZOOM;
  const mx = z.ox + fx / z.k;
  const my = z.oy + fy / z.k;
  return { k, ox: clamp(mx - fx / k, 0, 1 - 1 / k), oy: clamp(my - fy / k, 0, 1 - 1 / k) };
};

const ISLANDS = ARCHIPELAGOS.map((a) => ({ ...a, ...project(a.lat, a.lng) }));
const ISLAND_BOUNDS = ISLANDS.flatMap((p) => [
  { x: p.x - 30, y: p.y - 6 },
  { x: p.x + 30, y: p.y + 28 },
]);

const fitBox = (points: { x: number; y: number }[], aspect: number, whole: boolean): Box => {
  let b: Box = { x: 0, y: 0, w: VN_WIDTH, h: VN_HEIGHT };
  if (!whole && points.length > 0) {
    const xs = points.map((p) => p.x);
    const ys = points.map((p) => p.y);
    const x0 = Math.min(...xs) - PAD;
    const y0 = Math.min(...ys) - PAD;
    b = { x: x0, y: y0, w: Math.max(...xs) + PAD - x0, h: Math.max(...ys) + PAD - y0 };
  }
  const x0 = Math.min(b.x, ...ISLAND_BOUNDS.map((p) => p.x));
  const y0 = Math.min(b.y, ...ISLAND_BOUNDS.map((p) => p.y));
  const x1 = Math.max(b.x + b.w, ...ISLAND_BOUNDS.map((p) => p.x));
  const y1 = Math.max(b.y + b.h, ...ISLAND_BOUNDS.map((p) => p.y));
  b = { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
  const cx = b.x + b.w / 2;
  const cy = b.y + b.h / 2;
  const w = b.w / b.h < aspect ? b.h * aspect : b.w;
  const h = w / aspect;
  return { x: cx - w / 2, y: cy - h / 2, w, h };
};

/** Fill = which site, ring = status, square = subsidiary tenant (aggregated numbers). */
const SiteDot = ({ site, color, large }: { site: OpsSite; color: string; large?: boolean }) => (
  <span
    className={cn(
      "block shrink-0 ring-2 ring-offset-1 ring-offset-white",
      large ? "h-3.5 w-3.5" : "h-2.5 w-2.5",
      site.subsidiary ? "rounded-[3px]" : "rounded-full",
      STATUS[site.status].ring,
    )}
    style={{ background: color }}
    aria-hidden
  />
);

const Marker = ({
  site,
  color,
  left,
  top,
  selected,
  large,
  onSelect,
}: {
  site: OpsSite;
  color: string;
  left: number;
  top: number;
  selected: boolean;
  large: boolean;
  onSelect: () => void;
}) => {
  const st = STATUS[site.status];
  const label = `${site.name} (${site.province ?? tr("chưa ghi tỉnh")}): ${st.label}${site.alerts.length ? ` — ${site.alerts.join("; ")}` : ""}`;
  return (
    <div className="absolute -translate-x-1/2 -translate-y-1/2" style={{ left: `${left}%`, top: `${top}%` }}>
      {site.status === "critical" && (
        <span
          className="absolute left-1/2 top-1/2 h-7 w-7 -translate-x-1/2 -translate-y-1/2 rounded-full bg-red-400/30 motion-safe:animate-ping"
          aria-hidden
        />
      )}
      <button
        type="button"
        onClick={onSelect}
        aria-pressed={selected}
        aria-label={label}
        title={label}
        className={cn(
          "relative grid place-items-center rounded-full transition-colors",
          large ? "h-9 w-9" : "h-7 w-7",
          "focus-visible:outline-2 focus-visible:outline-bamboo-500",
          selected ? "bg-surface shadow-card ring-2 ring-bamboo-200" : "hover:bg-surface/70",
        )}
      >
        <SiteDot site={site} color={color} large={large} />
      </button>
    </div>
  );
};

export const SiteMapWidget = ({ sites, loading }: { sites: OpsSite[]; loading?: boolean }) => {
  const boxRef = useRef<HTMLDivElement>(null);
  const [size, setSize] = useState({ w: 600, h: HEIGHT });
  const [whole, setWhole] = useState(false);
  const [full, setFull] = useState(false);
  const [selectedId, setSelectedId] = useState<string>();
  const [zoom, setZoom] = useState<Zoom>(NO_ZOOM);
  const drag = useRef<{ x: number; y: number; moved: boolean } | null>(null);

  // Re-attached whenever the map moves between the card and the full-screen layer.
  useEffect(() => {
    const el = boxRef.current;
    if (!el) return;
    const ro = new ResizeObserver(([e]) =>
      setSize({ w: e.contentRect.width || 600, h: e.contentRect.height || HEIGHT }),
    );
    ro.observe(el);
    // Non-passive so the page does not scroll while zooming the map.
    const onWheel = (e: WheelEvent) => {
      e.preventDefault();
      const r = el.getBoundingClientRect();
      const factor = Math.exp(-e.deltaY * 0.0015);
      setZoom((z) => zoomAt(z, factor, (e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height));
    };
    el.addEventListener("wheel", onWheel, { passive: false });
    return () => {
      ro.disconnect();
      el.removeEventListener("wheel", onWheel);
    };
  }, [full]);

  useEffect(() => {
    if (!full) return;
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && setFull(false);
    const overflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    window.addEventListener("keydown", onKey);
    return () => {
      document.body.style.overflow = overflow;
      window.removeEventListener("keydown", onKey);
    };
  }, [full]);

  const toggleFull = () => {
    setFull((f) => !f);
    setZoom(NO_ZOOM);
  };

  const colorOf = useMemo(() => new Map(sites.map((s, i) => [s.id, SITE_COLORS[i % SITE_COLORS.length]])), [sites]);
  const points = useMemo(() => sites.map((s) => ({ site: s, ...project(s.lat, s.lng) })), [sites]);
  const fit = fitBox(points, size.w / size.h, whole);
  const box: Box = {
    x: fit.x + zoom.ox * fit.w,
    y: fit.y + zoom.oy * fit.h,
    w: fit.w / zoom.k,
    h: fit.h / zoom.k,
  };
  const pct = (x: number, y: number) => ({ left: ((x - box.x) / box.w) * 100, top: ((y - box.y) / box.h) * 100 });
  const selected =
    selectedId === undefined
      ? (sites.find((s) => s.status === "critical") ?? sites.find((s) => s.status === "warning"))
      : sites.find((s) => s.id === selectedId);

  const meta = (
    <div className="flex items-center gap-2">
      <ChipButton
        pressed={whole}
        onClick={() => {
          setWhole((w) => !w);
          setZoom(NO_ZOOM);
        }}
      >
        {tr("Toàn quốc")}
      </ChipButton>
      {full && (
        <ChipButton onClick={toggleFull}>
          <Minimize2 className="h-3.5 w-3.5" aria-hidden />
          {tr("Thoát toàn màn hình")}
        </ChipButton>
      )}
    </div>
  );

  const footer = (
    <ul
      className="m-0 flex w-full list-none flex-wrap items-center gap-x-4 gap-y-1.5 p-0 text-[11.5px] text-body"
      aria-label={tr("Chú giải")}
    >
      {(Object.keys(STATUS) as OpsSite["status"][]).map((k) => (
        <li key={k} className="inline-flex items-center gap-1.5">
          <span className={cn("h-2.5 w-2.5 rounded-full ring-2 ring-inset", STATUS[k].ring)} aria-hidden />
          {STATUS[k].label}
        </li>
      ))}
      <li className="inline-flex items-center gap-1.5">
        <span className="h-2.5 w-2.5 rounded-[3px] border-2 border-gray-500" aria-hidden />
        {tr("Tenant con (số tổng hợp)")}
      </li>
      <li className="text-muted">{tr("Màu điểm: từng cơ sở, xem danh sách bên cạnh")}</li>
      <li className="ml-auto">
        <Link to="/admin/org" className="font-semibold text-bamboo-700 underline-offset-2 hover:underline">
          {tr("Thêm tọa độ cơ sở")}
        </Link>
      </li>
    </ul>
  );

  const controls = [
    [tr("Phóng to"), Plus, () => setZoom((z) => zoomAt(z, 1.5, 0.5, 0.5)), zoom.k >= MAX_ZOOM],
    [tr("Thu nhỏ"), Minus, () => setZoom((z) => zoomAt(z, 1 / 1.5, 0.5, 0.5)), zoom.k === 1],
    [tr("Về khung ban đầu"), RotateCcw, () => setZoom(NO_ZOOM), zoom.k === 1],
    [full ? tr("Thoát toàn màn hình") : tr("Mở rộng toàn màn hình"), full ? Minimize2 : Maximize2, toggleFull, false],
  ] as const;

  const body = (
    <div className={cn("flex flex-col gap-3 sm:flex-row", full && "h-full")}>
      <div
        ref={boxRef}
        className={cn(
          "relative min-w-0 flex-1 touch-none select-none overflow-hidden rounded-xl border border-line/70 bg-[#eef4f7]",
          full && "min-h-[50vh] sm:h-full",
          zoom.k > 1 && "cursor-grab active:cursor-grabbing",
        )}
        style={full ? undefined : { height: HEIGHT }}
        onPointerDown={(e) => {
          if (e.button !== 0 || zoom.k === 1) return;
          drag.current = { x: e.clientX, y: e.clientY, moved: false };
        }}
        onPointerMove={(e) => {
          const d = drag.current;
          if (!d) return;
          const dx = e.clientX - d.x;
          const dy = e.clientY - d.y;
          if (!d.moved && Math.hypot(dx, dy) < 3) return;
          if (!d.moved) e.currentTarget.setPointerCapture(e.pointerId);
          drag.current = { x: e.clientX, y: e.clientY, moved: true };
          setZoom((z) => ({
            ...z,
            ox: clamp(z.ox - dx / size.w / z.k, 0, 1 - 1 / z.k),
            oy: clamp(z.oy - dy / size.h / z.k, 0, 1 - 1 / z.k),
          }));
        }}
        onPointerUp={() => {
          // Keep the drag flag until the click that follows, so a pan never deselects.
          setTimeout(() => (drag.current = null));
        }}
        onClick={(e) => !drag.current?.moved && e.target === e.currentTarget && setSelectedId("")}
      >
        <svg
          className="pointer-events-none absolute inset-0 h-full w-full"
          viewBox={`${box.x} ${box.y} ${box.w} ${box.h}`}
          preserveAspectRatio="none"
          aria-hidden
        >
          <path d={VN_PATH} fill="#f7f9f4" stroke="#b9c7bc" strokeWidth={(full ? 1.5 : 1) * (box.w / size.w)} />
          {ISLANDS.map((p) => (
            <g key={p.name}>
              {[-4, 0, 4].map((d) => (
                <circle key={d} cx={p.x + d} cy={p.y + (d ? 2 : -2)} r={0.9} fill="#9fb2a4" />
              ))}
            </g>
          ))}
        </svg>
        {ISLANDS.map((p) => {
          const at = pct(p.x, p.y);
          if (at.left < 0 || at.left > 100 || at.top < 0 || at.top > 100) return null;
          const half = p.name.length * 3 + 6;
          const left = Math.min(Math.max((at.left / 100) * size.w, half), size.w - half);
          return (
            <span
              key={p.name}
              className={cn(
                "pointer-events-none absolute -translate-x-1/2 whitespace-nowrap font-medium text-[#5f6b64]",
                full ? "text-[12px]" : "text-[10.5px]",
              )}
              style={{ left, top: `calc(${at.top}% + 7px)` }}
            >
              {p.name}
            </span>
          );
        })}
        {points.map(({ site, x, y }) => (
          <Marker
            key={site.id}
            site={site}
            color={colorOf.get(site.id) ?? SITE_COLORS[0]}
            {...pct(x, y)}
            selected={site.id === selected?.id}
            large={full}
            onSelect={() => setSelectedId(site.id === selected?.id ? "" : site.id)}
          />
        ))}
        <div className="absolute right-2 top-2 flex flex-col overflow-hidden rounded-lg border border-line/70 bg-surface/90 shadow-card">
          {controls.map(([label, Icon, onClick, disabled]) => (
            <button
              key={label}
              type="button"
              title={label}
              aria-label={label}
              disabled={disabled}
              onClick={onClick}
              className={cn(
                "grid place-items-center text-ink transition-colors hover:bg-bamboo-600 hover:text-white disabled:opacity-40 disabled:hover:bg-transparent disabled:hover:text-ink",
                full ? "h-9 w-9" : "h-7 w-7",
              )}
            >
              <Icon className={full ? "h-4 w-4" : "h-3.5 w-3.5"} aria-hidden />
            </button>
          ))}
        </div>
        {!loading && sites.length === 0 && (
          <p className="absolute inset-0 grid place-items-center px-6 text-center text-[12.5px] text-muted">
            {tr("Chưa có đơn vị nào có tọa độ. Quản trị nhập tỉnh và tọa độ cơ sở ở Cơ cấu tổ chức.")}
          </p>
        )}
      </div>
      {sites.length > 0 && (
        <ul
          className={cn(
            "m-0 flex list-none flex-col gap-1 overflow-y-auto p-0",
            full ? "max-h-[40vh] sm:max-h-none sm:w-[340px]" : "max-h-[280px] sm:w-[220px]",
          )}
          aria-label={tr("Danh sách cơ sở")}
        >
          {sites.map((s) => {
            const st = STATUS[s.status];
            const open = s.id === selected?.id;
            // Full screen has room for every site's alerts, so the list becomes the map's detailed legend.
            const detailed = open || full;
            return (
              <li key={s.id}>
                <button
                  type="button"
                  aria-expanded={open}
                  onClick={() => setSelectedId(open ? "" : s.id)}
                  className={cn(
                    "w-full rounded-lg px-2.5 py-1.5 text-left transition-colors",
                    full ? "text-[13px]" : "text-[12px]",
                    open ? listItemSelectedClass : listItemHoverClass,
                  )}
                >
                  <span className="flex items-center gap-2 font-semibold text-ink">
                    <SiteDot site={s} color={colorOf.get(s.id) ?? SITE_COLORS[0]} />
                    <span className="truncate">{s.name}</span>
                  </span>
                  <span className="block text-muted">
                    <span className={cn("font-medium", st.text)}>{st.label}</span>
                    {" · "}
                    {[s.province, trf("{0} chờ", [s.open_tasks]), trf("{0} quá hạn", [s.overdue_tasks])]
                      .filter(Boolean)
                      .join(" · ")}
                  </span>
                  {detailed &&
                    (s.alerts.length ? (
                      s.alerts.map((a) => (
                        <span key={a} className={cn("block", st.text)}>
                          {a}
                        </span>
                      ))
                    ) : (
                      <span className="block text-bamboo-700">{tr("Không có cảnh báo")}</span>
                    ))}
                </button>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );

  if (!full) {
    return (
      <ChartWidget title={tr("Cơ sở và cảnh báo")} meta={meta} footer={footer}>
        {body}
      </ChartWidget>
    );
  }

  // The dashboard cards use backdrop-filter, which would trap a fixed child; render the full-screen layer on <body>.
  return (
    <>
      <ChartWidget title={tr("Cơ sở và cảnh báo")} meta={meta}>
        <div className="grid place-items-center rounded-xl border border-dashed border-line" style={{ height: HEIGHT }}>
          <ChipButton onClick={toggleFull}>
            <Minimize2 className="h-3.5 w-3.5" aria-hidden />
            {tr("Thoát toàn màn hình")}
          </ChipButton>
        </div>
      </ChartWidget>
      {createPortal(
        <div
          className="fixed inset-0 z-[1100] flex bg-canvas p-3 sm:p-5"
          role="dialog"
          aria-modal="true"
          aria-label={tr("Cơ sở và cảnh báo")}
        >
          <ChartWidget title={tr("Cơ sở và cảnh báo")} meta={meta} footer={footer} className="h-full w-full">
            {body}
          </ChartWidget>
        </div>,
        document.body,
      )}
    </>
  );
};
