# Neovim 0.12.7 Targeted Tune-up Design

## Intent

Apply the selected low-risk performance and UI/QoL improvements to the existing Neovim 0.12.7 configuration. Preserve its plugin set, visual identity, workflows, and deliberate performance choices. A single headless baseline completed cleanly in 125.6 ms, so broad startup optimization is not justified.

## Goals

- Bound Markdown numbered-list renumbering to the list suffix actually scanned instead of replacing every line through EOF.
- Avoid redundant global `LineNr`/`CursorLineNr` highlight writes when the effective mode color has not changed; reset that cache on colorscheme changes.
- Show enough path context to distinguish duplicate buffer basenames in the tabline while leaving unique names unchanged.
- Replace the spell-suggestion notification plus `input()` flow with the already configured `vim.ui.select` picker, retaining multi-digit choices and cancellation.
- Show a non-actionable `No recent files` dashboard row when appropriate and ask for confirmation before dashboard-triggered `Lazy sync`.
- Pin both CI Neovim installations to v0.12.7 and update current version references in `AGENTS.md` and `init.lua`. Update the cheatsheet's `z=` description.
- Preserve the user's existing edits to `lua/config/health.lua`.

## Non-goals and anti-goals

- No new plugins, dependencies, plugin-manager migration, colorscheme/layout redesign, or float-opacity change.
- No `vim.pack`, `ui2`, native autocomplete, native snippets, aggressive tabline caching, Mason loading changes, linter event changes, terminal lifecycle changes, or session filtering changes.
- No rewriting of historical reports or old design/plan documents that accurately describe earlier 0.12.6 work.
- No diagnostic-jump API migration in this pass: `float = true` is only soft-deprecated for 0.14, and the existing automatic diagnostic float makes an untested `on_jump` change riskier than useful.
- No test suite, stress harness, plugin update/install, or broad formatter run.

## Constraints

- Neovim 0.12.7, Lua/LuaJIT, lazy.nvim, Snacks, and the existing builtin UI modules.
- Follow `AGENTS.md`, including named `clear = true` autocmd groups, Stylua style, byte-offset highlights, and existing intentional shortcuts.
- Verification is limited to simple headless assertion checks, a clean headless boot, and Stylua checks on touched Lua files. Interactive picker, dashboard, and diagnostic-float behavior remains unverified.
- Do not commit, push, or overwrite unrelated user work.

## Approaches

1. **Selected: targeted tune-up.** Make the narrow changes above at their owning modules. It provides concrete runtime and usability gains without changing the config's architecture.
2. **Rejected: broader runtime overhaul.** Additionally changing lint triggers, terminal cleanup, session filtering, Mason loading, and float opacity would alter more behavior for smaller expected gains and require broader interactive validation.

## Implementation outline

- `lua/config/markdown.lua`: track the scanned prefix length in `renumber_below` and pass that bounded replacement to `nvim_buf_set_lines`; preserve nested-list and termination semantics.
- `lua/custom/ui/theme.lua`: cache the applied effective mode state, clear it in `snapshot()`, and return early for duplicate transitions.
- `lua/custom/ui/tabline.lua`: derive display names from full buffer paths, using the shortest unique parent suffix only for duplicate basenames; continue escaping `%` for tabline rendering.
- `lua/config/keymaps.lua`: use `vim.ui.select` for `z=` and leave the diagnostic mappings unchanged.
- `lua/custom/ui/dashboard.lua`: add the empty-recent row/highlight without changing `<CR>` row mapping; wrap Lazy sync in a default-No confirmation.
- `CHEATSHEET.md`, `AGENTS.md`, `init.lua`, `.github/workflows/smoke-test.yml`: update current user-facing/version references only.

## Verification

Use temporary assert-based headless checks for bounded Markdown edits, duplicate tab labels, spell-picker cancellation/selection, dashboard empty state, and redundant highlight suppression as practical. Run one ordinary headless boot and `stylua --check` only on touched Lua files. Do not run repository test or stress suites.

## Remaining risks

- Path suffix logic can produce longer tabs in duplicate-heavy sessions.
- Picker presentation changes the number-first spell workflow to a searchable selection workflow.
- Dashboard update prompts intentionally interrupt accidental one-key updates.
- Static/headless checks cannot fully judge interactive layout, picker ergonomics, or terminal UI behavior.
