# Verify main 44d93a3 with fresh dylib (worktree verify, branch arm-verify)
- [x] 1 main build/liblothal_core.dylib: gitignored (/build/), loaded via lothal.gdextension res://build/...; STALE: sha a53e9bad..., 0 "mix_n" strings (30 Nov); fresh native-arch release sha 2663727e..., has mix_n
- [x] fresh dylib built (cargo build --release, rust/), copied to verify/build/, godot --import ok
- [x] 2 full suite: 16 fails == BASELINE by name (0 new); cargo test 33 pass. (SR tail slow, not arm-related)
- [ ] 3 four mutation proofs rerun
- [ ] 4 permutation matrix test (tests/test_arm_matrix.gd) + mutation proof
- [ ] 5 fixes: quad motor-out warning, coax per-level, Rust rear-pair, audio/recorder/bench
- [ ] merge --no-ff to main, copy dylib to main/build (ignored)
- matrix: tests/test_arm_matrix.gd written, first run 1538/153 fail, triage agent running
- fixes done: dead-motor skip, plain-quad cannot-hold (characteristic), rear flags (Rust), CoM snap 2% arm; matrix left red: toothpick 2.28 deg (startup transient, plateau from 1 s to 6 s, not arm related)
