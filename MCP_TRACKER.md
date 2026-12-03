# MCP server tracker
- [x] DsHud.warning_lines static (UI + MCP share it)
- [x] src/mcp/mcp_core.gd
- [x] tools/mcp_bridge.gd
- [x] mcp/lothal-mcp.mjs
- [x] tests/test_mcp.gd (45 checks, one+ per tool), tests/test_mcp_e2e.gd + tests/mcp_e2e.mjs; both in run_tests SUITES ("mcp", "mcp e2e")
- [x] README section
- [x] smoke test through node (initialize, tools/list, create_project hex, list_projects, get_results) OK
- [x] NOTE: build/liblothal_core.dylib was STALE (no FlightLaw.mix_n, pre arm-count); rebuilt from rust/ (old copy /tmp/liblothal_core.dylib.stale)

## Mutation proofs (suite TestMcp, 45 checks green unmutated)
- M1 skip revision check (mcp_core._check_revision): 7 red (STALE x5, ATOMIC witness, delete) -> restored, green
- M2 drop one warning in results: PARITY (warnings) red -> restored
- M3 ignore arm_count in create_project: 3 red (hex six motors, zero arms, HEX motor-out) -> restored
- M4 non-atomic write (ProjectContainer.write temp := target): ATOMIC witness red -> restored (git diff shows only ds_hud + run_tests)
