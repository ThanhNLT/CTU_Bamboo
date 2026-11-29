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

import type { ThemeConfig } from "antd";

export const bambooTableTheme: ThemeConfig = {
  components: {
    Table: {
      headerBg: "transparent",
      headerColor: "var(--color-muted)",
      headerSplitColor: "transparent",
      borderColor: "var(--color-line)",
      rowHoverBg: "color-mix(in srgb, var(--color-bamboo-200) 50%, transparent)",
      cellPaddingBlockSM: 10,
      cellPaddingInlineSM: 8,
      cellFontSizeSM: 13,
      headerBorderRadius: 0,
    },
  },
};
