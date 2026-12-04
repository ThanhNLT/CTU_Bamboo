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

import { BookOpen, Check, ChevronDown, Sparkles, X } from "lucide-react";
import { useEffect, useId, useRef, useState, type KeyboardEvent, type ReactNode } from "react";

import { cn } from "../../../utils/cn";
import type { Assistant } from "../types";
import { tr } from "../../../i18n";

const SUGGESTIONS = [
  tr("Đề nghị mua sắm từ 50 triệu đồng do ai duyệt?"),
  tr("Cần bao nhiêu báo giá khi mua hàng?"),
  tr("Nhà cung cấp mới được thêm vào danh mục thế nào?"),
];

/** Hover and selected states mirror the app sidebar: solid bamboo on hover, the glass-green gradient when chosen. */
const AssistantPicker = ({
  assistants,
  value,
  onChange,
  labelledBy,
}: {
  assistants: Assistant[];
  value?: string;
  onChange: (id: string) => void;
  labelledBy: string;
}) => {
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const rootRef = useRef<HTMLDivElement>(null);
  const buttonRef = useRef<HTMLButtonElement>(null);
  const listId = useId();
  const current = assistants.find((a) => a.id === value);

  useEffect(() => {
    if (!open) return;
    const onDown = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) setOpen(false);
    };
    document.addEventListener("pointerdown", onDown);
    return () => document.removeEventListener("pointerdown", onDown);
  }, [open]);

  const show = () => {
    if (!assistants.length) return;
    setActive(
      Math.max(
        0,
        assistants.findIndex((a) => a.id === value),
      ),
    );
    setOpen(true);
  };
  const pick = (id: string) => {
    onChange(id);
    setOpen(false);
    buttonRef.current?.focus();
  };

  const onKeyDown = (e: KeyboardEvent) => {
    if (!assistants.length) return;
    if (!open) {
      if (["ArrowDown", "ArrowUp", "Enter", " "].includes(e.key)) {
        e.preventDefault();
        show();
      }
      return;
    }
    if (e.key === "ArrowDown") {
      e.preventDefault();
      setActive((i) => (i + 1) % assistants.length);
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      setActive((i) => (i - 1 + assistants.length) % assistants.length);
    } else if (e.key === "Home" || e.key === "End") {
      e.preventDefault();
      setActive(e.key === "Home" ? 0 : assistants.length - 1);
    } else if (e.key === "Enter" || e.key === " ") {
      e.preventDefault();
      const a = assistants[active];
      if (a) pick(a.id);
    } else if (e.key === "Escape" || e.key === "Tab") {
      setOpen(false);
    }
  };

  return (
    <div ref={rootRef} className="relative">
      <button
        ref={buttonRef}
        type="button"
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={open ? listId : undefined}
        aria-labelledby={labelledBy}
        aria-activedescendant={open ? `${listId}-${active}` : undefined}
        onClick={() => (open ? setOpen(false) : show())}
        onKeyDown={onKeyDown}
        className={cn(
          "inline-flex h-8 max-w-[260px] items-center gap-2 rounded-ui border bg-surface pl-3 pr-2 text-[12.5px] font-semibold text-ink",
          "outline-none transition-colors hover:border-bamboo-400 focus-visible:border-bamboo-400 focus-visible:ring-3 focus-visible:ring-bamboo-100",
          open ? "border-bamboo-400 ring-3 ring-bamboo-100" : "border-line",
        )}
      >
        <span className="truncate">{current?.name ?? tr("Chọn trợ lý")}</span>
        <ChevronDown
          className={cn("h-4 w-4 shrink-0 text-muted transition-transform", open && "rotate-180")}
          aria-hidden
        />
      </button>
      {open && (
        <ul
          id={listId}
          role="listbox"
          aria-labelledby={labelledBy}
          className="absolute left-0 top-full z-30 m-0 mt-1.5 flex min-w-full max-w-[320px] list-none flex-col gap-0.5 rounded-xl border border-[var(--glass-card-edge)] bg-[var(--surface-solid)] p-1.5 shadow-card"
        >
          {assistants.map((a, i) => {
            const selected = a.id === value;
            return (
              <li
                key={a.id}
                id={`${listId}-${i}`}
                role="option"
                aria-selected={selected}
                onPointerEnter={() => setActive(i)}
                onClick={() => pick(a.id)}
                className={cn(
                  "flex h-9 cursor-pointer items-center gap-2 whitespace-nowrap rounded-xl px-2.5 text-[13px]",
                  "transition-[background-color,box-shadow,color] duration-200",
                  selected
                    ? "bg-[linear-gradient(180deg,#3e8a4f_0%,#2f7a3e_55%,#1f5e2e_100%)] font-semibold text-white shadow-glass-active"
                    : i === active
                      ? "bg-bamboo-600 text-white"
                      : "text-body hover:bg-bamboo-600 hover:text-white",
                )}
              >
                <span className="min-w-0 flex-1 truncate">{a.name}</span>
                {selected && <Check className="h-4 w-4 shrink-0" aria-hidden />}
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
};

export const ChatArea = ({
  assistants,
  assistantId,
  onAssistant,
  docLabel,
  onClearDoc,
  scrollKey,
  empty,
  canAsk,
  onSuggestion,
  input,
  children,
  className,
}: {
  assistants: Assistant[];
  assistantId?: string;
  onAssistant: (id: string) => void;
  docLabel?: string;
  onClearDoc: () => void;
  scrollKey: string;
  empty: boolean;
  canAsk: boolean;
  onSuggestion: (s: string) => void;
  input: ReactNode;
  children: ReactNode;
  className?: string;
}) => {
  const scrollRef = useRef<HTMLDivElement>(null);
  const current = assistants.find((a) => a.id === assistantId);
  const pickerLabelId = useId();

  useEffect(() => {
    const el = scrollRef.current;
    if (el) el.scrollTo({ top: el.scrollHeight, behavior: "smooth" });
  }, [scrollKey]);

  return (
    <section
      aria-label={tr("Hỏi trợ lý")}
      className={cn("flex min-h-0 flex-col rounded-2xl border border-line bg-surface shadow-card", className)}
    >
      <div className="flex flex-wrap items-center justify-between gap-2 px-4 pt-4 sm:px-5">
        {assistants.length > 1 ? (
          <div className="flex items-center gap-2 text-[12.5px] text-body">
            <span id={pickerLabelId}>{tr("Trợ lý")}</span>
            <AssistantPicker
              assistants={assistants}
              value={assistantId}
              onChange={onAssistant}
              labelledBy={pickerLabelId}
            />
          </div>
        ) : (
          <span className="inline-flex items-center gap-1.5 text-[13px] font-semibold text-ink">
            <BookOpen className="h-4 w-4 text-bamboo-600" aria-hidden />
            {current?.name ?? tr("Tri thức")}
          </span>
        )}
        {current && (
          <span className="inline-flex h-6 shrink-0 items-center rounded-full border border-line px-2.5 text-[11.5px] text-body">
            Ollama · {current.model}
          </span>
        )}
      </div>

      <div className="flex flex-wrap items-center gap-x-3 gap-y-1 px-4 pt-3 sm:px-5">
        {docLabel && (
          <span className="inline-flex h-7 items-center gap-1.5 rounded-full border border-bamboo-200 bg-surface pl-1.5 pr-3 text-[12px] font-semibold text-bamboo-800">
            <button
              type="button"
              onClick={onClearDoc}
              aria-label={tr("Bỏ giới hạn tài liệu")}
              className="grid h-5 w-5 place-items-center rounded-ui text-bamboo-700 hover:bg-bamboo-200/60"
            >
              <X className="h-3.5 w-3.5" aria-hidden />
            </button>
            {tr("Đang hỏi trong: ")} {docLabel}
          </span>
        )}
        <span className="text-[11.5px] text-muted">
          {tr("Chỉ trả lời từ tài liệu đang hiệu lực trong Thư viện tri thức mà bạn được xem")}
        </span>
      </div>

      <div ref={scrollRef} className="min-h-0 flex-1 overflow-y-auto px-4 py-4 sm:px-5" aria-live="polite">
        {empty ? (
          <div className="flex h-full flex-col items-center justify-center gap-2 py-10 text-center">
            <span className="grid h-11 w-11 place-items-center rounded-ui bg-bamboo-50 text-bamboo-600" aria-hidden>
              <Sparkles className="h-5 w-5" />
            </span>
            <p className="text-[15px] font-semibold text-ink">{tr("Bạn cần hỏi gì?")}</p>
            <p className="max-w-sm text-[12.5px] text-muted">
              {tr(
                "Hỏi về quy chế, quy trình và hướng dẫn. Câu trả lời luôn kèm nguồn, và trợ lý chỉ đọc tài liệu bạn có quyền xem. Mô hình chạy cục bộ nên có thể mất vài chục giây.",
              )}
            </p>
          </div>
        ) : (
          <div className="mx-auto flex max-w-[860px] flex-col gap-6">{children}</div>
        )}
      </div>

      <div className="border-t border-line/70 px-4 pb-4 pt-3 sm:px-5">
        <div className="mx-auto max-w-[860px]">
          <div className="mb-2.5 flex gap-1.5 overflow-x-auto pb-0.5">
            {SUGGESTIONS.map((s) => (
              <button
                key={s}
                type="button"
                onClick={() => onSuggestion(s)}
                disabled={!canAsk}
                className="h-7 shrink-0 whitespace-nowrap rounded-full bg-black/[0.045] px-3 text-[12px] font-medium text-ink transition-colors hover:bg-bamboo-200/60 hover:text-bamboo-800 disabled:opacity-50 focus-visible:outline-2 focus-visible:outline-offset-1 focus-visible:outline-bamboo-500"
              >
                {s}
              </button>
            ))}
          </div>
          {input}
        </div>
      </div>
    </section>
  );
};
