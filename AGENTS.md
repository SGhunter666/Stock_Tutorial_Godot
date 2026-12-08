# Project Agent Guidelines

## Testing & Quality Gates
- Always run both headless test suites before finishing any code or data change:
  - Unit tests: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
  - Integration test: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
- Maintain 100% key parity between `locales/zh_CN.json` and `locales/en.json`.
- Keep `core/` free of UI dependencies and preserve save backward compatibility.

## Working with Hunter
- Continue independently and make routine, reversible decisions without asking Hunter.

## Git Workflow
- Keep changes local by default. Use GitHub, stage, commit, or push only when Hunter explicitly asks to submit the work, and follow the scope of that request.
