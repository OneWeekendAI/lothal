# Heavy Lift X4 tracker (branch feat/heavy-lift-x4)
- [x] worktree, .godot + build/liblothal_core.dylib copied from main (both untracked)
- [x] catalogue: frame x4 (9300 g), motor X8 G2 KV100, prop Hobbywing 30x11 (authored blade, C_T derived), ESC integrated 4ch
- [x] drone_class heavy_lift_x4 (before X8 in order); class_picker SIZE_ORDER updated
- [ ] Blender GLB + ASSETS.txt
- [ ] tests/test_heavy_lift_x4.gd + mutations
- [ ] other tests updated (bmp_classes, counts)
- [ ] targeted suites, full suite vs 17 known failures
- [ ] screenshot, commit
- [x] GLB+ASSETS, test_heavy_lift_x4 (22 pass, 6 mutations proven), X8 pin verified on main
- [x] suites fixed for X4 (class picker tie, bmp classes, motor presets/current + fixture, authored blade, DShot exemption for integrated ESC, X8 catalog-gap lists)
- [x] screenshot /tmp/heavy_x4_design.png
- [ ] full suite rerun, commit
Open: BEMT forward fixed point residual blows up at V_edge=0 for the scaled-chord 30x11 (rpm 4300 too); bemt suites already fail on main for prop_30x105x2.
