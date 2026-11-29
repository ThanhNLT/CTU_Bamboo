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

/*
 * Hover/selected states for lists. The pale tints (bamboo-50, canvas) almost vanish on the white glass cards,
 * so every list states its selection with a solid fill or an accent bar instead.
 */

/** Single-line navigation (menus, folders, history): same look as the app sidebar. */
export const navItemActiveClass =
  "bg-[linear-gradient(180deg,#3e8a4f_0%,#2f7a3e_55%,#1f5e2e_100%)] font-semibold text-white shadow-glass-active";
export const navItemIdleClass = "text-body hover:bg-bamboo-600 hover:text-white";

/** Multi-line items whose own colours (status, overdue) must stay readable: tinted fill plus a left accent bar. */
export const listItemSelectedClass =
  "bg-bamboo-200 ring-1 ring-inset ring-bamboo-300 shadow-[inset_4px_0_0_var(--color-bamboo-600)]";
export const listItemHoverClass = "hover:bg-black/[0.05]";

/** Table rows. */
export const rowSelectedClass = "bg-bamboo-200 shadow-[inset_4px_0_0_var(--color-bamboo-600)]";

/** Toggle chips and filter pills. */
export const chipOnClass = "bg-bamboo-600 text-white shadow-glass-active";
export const chipOffClass = "bg-black/[0.045] text-body hover:bg-black/[0.08] hover:text-ink";
