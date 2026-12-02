# Vermintide 2 animation research

Start with a named weapon and a reproducible action, such as a stationary heavy release with no confirmed hit. Record the game build, equipped item and skin, selected action, input sequence, and any known attack-speed modifiers. If using footage, record which times are visibly observed and which are inferred. Follow the [weapon motion reference workflow](../combat/weapon-motion-reference.md) once you have identified and sampled the clip.

## Pick the tool for the question

| Question | Evidence to use |
| --- | --- |
| Which weapon template, input branch, chain window, hit frame, or camera script applies? | Unpack the relevant installed resource and read its LuaJIT bytecode with LJD. Follow the item, action selector, action implementation, and dispatched event. |
| Which clip, playback rate, transition, layer, recovery, or bone mask does that event select? | Decode the compiled `.state_machine`. Check reachable state IDs, conditions, resource IDs, rate expressions, and the bone names assigned to the mask. |
| How do the weapon, arm joints, and camera move? | Sample the verified `.animation` on its canonical `.unit` with the Viewer. Compare sampled transforms with the right live capture and provenance. |
| How does an engine-native function implement a remaining behavior? | Inspect the local executable or relevant DLL statically with Ghidra. Cross-check the function against its registration, callers, and the relevant resource or capture. |

The existing hammer findings below come from the installed Lua, compiled controller, Viewer samples, and footage. The Ghidra route is for separate native questions such as how a controller evaluates a mask or combines camera transforms after a Lua engine call.

## Recover the installed Lua action chain

1. Read the installed build ID from Steam's `steamapps/appmanifest_552500.acf` and locate the bundle for the relevant logical package. For the recorded Steam build `25901688`, `resource_packages/game_scripts` is `bundle/4781bad4b7d3a395`, with SHA-256 `636b1153ca5399d38f5489874e92fbc4341152df777485724e0d5b79504524A4`. Re-resolve the bundle and record any sibling patch on another build. Keep the unpacker's normal patch handling enabled. The `list` command can confirm that the intended resource is present before extraction. If the package lacks the needed module, check its DLC or feature package.
2. Extract only the files needed into a fresh directory outside the repo. The local VT2 Bundle Unpacker `0.5.1`, shipped with the Viewer and the Bitsquid Blender Tools `0.8.3` parser package, reads the game installation's shared compression dictionary. Its resource-name dictionary supplies logical names for known hashes. Preserve the extracted resource bytes separately from the decompiled output.
3. Check the resource's bytecode header before removing any wrapper. The recorded hammer script has a 12-byte resource header followed by `1B 4C 4A 02`, which is LuaJIT revision 2. The local checkout of `Aussiemon/ljd` at commit `2ed0381b2e563531b0fe8de0a574cea8e6a04478` selects revision 2 from the file header. Run it in its default strict mode with the Viewer Python environment, currently CPython `3.13.11`. Treat assertion failures, decoded warnings, unresolved constants, or guessed control flow as incomplete evidence and inspect the relevant bytecode or corroborating callers.
4. Follow the active item through weapon template and action selection. Inspect the ordered allowed-chain rows and input buffering, then the action implementation that writes the speed and sends the animation event. Interpret damage windows with the action's time scale and direction or hit-stop overrides. Save source build, resource names, raw and decompiled hashes, exact line ranges, and how any wall-clock time was derived.

This PowerShell example uses the workstation's local installation and the retained LJD checkout. Substitute the paths or resource names for another machine or build. The expected SHA-256 for the strict decompiled hammer script on this build is `097E44C3CEA5272EE1862E25AA993564F90019A886E05788F9D15384C9496D2F`.

```powershell
$game = 'C:/Program Files (x86)/Steam/steamapps/common/Warhammer Vermintide 2'
$unpack = 'D:/TOOLS/Vermintide2/package-0.8.3/unpacking'
$viewer = 'C:/Users/Drako/Desktop/_CRIMSON_CARNAGE_DEV/VermintideViewer'
$ljd = Join-Path $env:TEMP 'hearth-vt2-lua-da4fcd87c84d4ed2a4dd84fb46fe7503/ljd-tool/main.py'
$out = Join-Path $env:TEMP ('vt2-hammer-research-' + [guid]::NewGuid().ToString('N'))
$bundle = Join-Path $game 'bundle/4781bad4b7d3a395'
$entry = 'scripts/settings/equipment/weapon_templates/2h_hammers.lua'
$expected = '636B1153CA5399D38F5489874E92FBC4341152DF777485724E0D5B79504524A4'
if ((Get-FileHash -LiteralPath $bundle -Algorithm SHA256).Hash -ne $expected) {
    throw 'Bundle differs from the documented build. Resolve its package and header again.'
}

New-Item -ItemType Directory -Path $out | Out-Null
& "$unpack/unpacker.exe" --dict "$unpack/dictionary.csv" list $bundle | Select-String -SimpleMatch $entry
& "$unpack/unpacker.exe" --dict "$unpack/dictionary.csv" extract --include $entry $bundle $out
if ($LASTEXITCODE -ne 0) { throw 'Bundle extraction failed.' }

$raw = Join-Path $out $entry
$bytes = [IO.File]::ReadAllBytes($raw)
if ($bytes.Length -lt 16 -or [BitConverter]::ToString($bytes, 12, 4) -ne '1B-4C-4A-02') {
    throw 'Unexpected LuaJIT header.'
}
$bytecode = Join-Path $out '2h_hammers.ljbc'
$source = Join-Path $out '2h_hammers.strict.lua'
[IO.File]::WriteAllBytes($bytecode, $bytes[12..($bytes.Length - 1)])
& "$viewer/.venv/Scripts/python.exe" $ljd --file $bytecode --output $source
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $source -PathType Leaf)) {
    throw 'Strict LJD decompilation failed.'
}
Get-FileHash -LiteralPath $raw, $bytecode, $source -Algorithm SHA256
rg -n 'allowed_chain_actions|anim_event|anim_time_scale|damage_window' $source
```

For the hammer, useful follow-up resources are `scripts/helpers/action_utils.lua`, the player input extension and state helper, `weapon_unit_extension.lua`, and `action_melee_start.lua` and `action_sweep.lua`. For a camera question, follow the first-person system and camera extension through the camera follow state, carrier, and manager. Separate a clip's animated camera from input look, recoil, shake, and any conditional contact branch.

Resolve an unmapped resource with the Viewer's `vt2.upstream.IDString64.from_str(path).ID`. It uses MurmurHash64A with seed zero and the exact UTF-8 logical path without the extension. Resource types are separate from the 64-bit path hash. Controller event IDs use the upper 32 bits. If a name is still uncertain, keep its typed numeric ID and trace the emitting action or referring resource.

## Decode the controller and sample the rig

1. Load the relevant canonical first-person rig and verified controller from the prepared Viewer cache. For the shared hammer rig, the logical controller path is `units/beings/player/first_person_base/state_machines/melee/2h_hammer`. The audited `.state_machine` is `CD700C4CFDAC1556.state_machine` with SHA-256 `8ea6d78b9bb5836b87b3c5a67412f1434da7e1171e5dcb3a1be4e0c14e2f9625`. Use a decoder that resolves transition events, masks, and playback expressions, such as the retained `evidence/controller/inspect_controller.py` and `report.json` in the local remaining-attacks bundle.
2. Record the exact event and destination state, source clip resource ID, blend duration and sync mode, layer and bone weights, rate expression, and recovery and contact branches. Keep authored clip seconds, gameplay action units, and observed elapsed seconds explicit. A held charge can be interrupted before the end of its raw source clip. A transition can advance the new clip during the blend. [Stingray clip state properties](https://help.autodesk.com/cloudhelp/ENU/Stingray-Help/stingray_help/animation/animation_controllers/clip_state_properties.html) and [Stingray transitions](https://help.autodesk.com/cloudhelp/ENU/Stingray-Help/stingray_help/animation/animation_controllers/transitions.html) describe those serialized concepts.
3. Sample the isolated resource on `units/beings/player/first_person_base/chr_first_person_base.unit` with the [project exporter](../../game/tools/export_fp_motion_reference.py). Verify resource ID and hash, sample count, exact endpoint, and available tracks. `camera_node` is scene node `175` on this rig. Use the camera track under that name. The rig has no verified separate head track. The standard socket export records the weapon attachments. Inspect `j_righthand` and `j_lefthand` for the actual wrists and `j_rightforearm` and `j_leftforearm` for the elbows, using named scene-node lookup and `evaluate_pose()` at the same times.
4. Compare idle, chamber, crossing, contact, and recovery against a capture of the equipped hammer. Use a known or recorded FOV and stationary world landmarks when checking camera direction. Qualify unknown timing, player look, live speed buffs, and hit reactions. A transform report describes the sampled resource and a static mask describes weighting. The player's final view depends on live state and composition.

### Worked example on the audited hammer build

| Action evidence | Incoming event | Layer 2 state | Clip and resource ID |
| --- | --- | ---: | --- |
| Normal left-heavy load | `attack_swing_charge` | 8 | `heavy_swing_left_charge`, `5C25A3794ACA1D84` |
| Left-heavy release | `attack_swing_heavy` | 7 | `heavy_swing_left`, `CCBC471EDB146AEE` |
| Ordinary right-heavy follow-up load | `attack_swing_charge_right` | 33 | `heavy_swing_right_charge_pose`, `596E0A846FECCC83` |
| Full right-charge asset route | `attack_swing_charge_hold` | 14 | `heavy_swing_right_charge`, `A03F0C9198F4326E` |
| Right-heavy release | `attack_swing_heavy_right` | 16 | `heavy_swing_right`, `02FCFB8B6C55E74D` |
| First ordinary tap | `attack_swing_down_left` | 12 | `swing_left_down`, `CC4A8DAA6933C2BD` |
| Second ordinary tap | `attack_swing_down_right` | 17 | `swing_right_down`, `D4E21763FE6D7D55` |
| Third ordinary tap | `attack_swing_left` | 2 | `swing_left`, `0E70FF1F341D1BB0` |
| Literal right swing route in the controller | `attack_swing_right` | 1 | `swing_right`, `C14694876225AAEF` |

The ordinary template audit found action branches for the three listed taps. The literal right event requires separate runtime provenance before assigning it an ordinary input branch or damage window. godot_rpg_game has its own four-step light sequence. See [Combat and player](../combat/combat-and-player.md) for current controls and variant selection.

The left-heavy charge begins blending over `0.3 s` and plays at the authored rate of `1.0`. The release starts at source time zero during a `0.2 s` blend and reads `attack_speed`. For an unbuffed held input, the ordered hold blocker keeps the charge active through `1.5 s`. The full charge resource is about `2.167 s`. The raw left release is `1.1 s` and its main fast hammer-head arc lasts about `0.22 s` within that clip. The sampled camera turns about `6.37°` right at release time `0.375 s`, then about `6.54°` left at `0.688 s`, relative to a shared idle baseline. Recovery mask `16` gives zero weight to camera and aim, so the outgoing attack camera blends toward the lower layer. Keep this mask separate from the raw recovery camera samples.

The installed first-person attachment map links `j_rightweaponattach` to weapon `node0`. The inspected Empire `wpn_2h_hammer_03_t1` has an identity root and its authored mesh extends toward the head along converted local `+Y`. The narrow cap that leads the left-heavy cut faces approximately local `−Z`. Those are measured features of that mesh and mount. Record the target weapon's own grip and face axes when applying this comparison to a different model.

### Chain the next action from the current pose

The installed input extension stores one press or release edge with an expiry timer. The inspected default and profile setting are `0.50 s` for ordinary input. A hold is read live. If the selector consumes a buffered press that the player has already released, resetting the buffer converts it into a release with a fresh timer. The next charge can then resolve to a light on a subsequent update. Repeated clicks can refresh or replace the slot, subject to edge debounce. Holding through the swing supplies no fresh edge for an active combo. The idle default can start a new charge from a live hold after the current action has naturally ended. See `scripts_unit_extensions_default_player_unit_player_input_extension.strict.lua` lines 281–365 and `scripts_unit_extensions_default_player_unit_states_player_character_state_helper.strict.lua` lines 747–767, 1107–1157 and 1320–1334 in the retained hammer evidence. These are source-level input rules. Exact execution on a same-frame press and release depends on the live input poll.

The ordinary hammer's first down-light opens its follow-up at `0.70` action units and enters `default_left`, which emits `attack_swing_charge_right`. The second down-light opens at `0.70` and enters `default_right`, which emits `attack_swing_charge_left`. The third light opens at `0.75` and enters the ordinary opener. At the unbuffed light rate of `0.9`, these first eligible follow-ups are about `0.778` or `0.833 s` after the prior release begins. The early direction branch on the first two attacks lasts through `1.8` action units, after which a new input takes the opener.

The handoff starts from the active swing, hit reaction, or recovery pose. The accepted press sends a charge event and the accepted release sends the next swing event, without firing `attack_finished` for the interrupted action. The ordinary directional charge-pose edges blend over `0.20 s`. Lateral and down-light swing edges blend over `0.15 s` and `0.20 s` respectively. A swing that completes on its own enters recovery state `27` with a `0.30 s` blend. That state can still accept the next move and otherwise fades to empty attack idle on `attack_finished`. The controller's blend durations and the input gates use different clocks.

See the retained strict hammer template around lines 6–174, 516–555, 676–714, and 999–1038 and controller layer 2 in `hammer-remaining-attacks-20e08090b5/evidence`. These are the ordinary installed hammer routes. Use the same handoff principle for the separately authored godot_rpg_game combo.

### Calculate a hit and select the response

1. **Sample the damage window.** The installed hammer actions use baked weapon poses in first-person root space, with interpolated substeps up to `1/60 s`. The active action boundaries are scaled by the attack rate, and there is one final closure sample after leaving the window. The engine runs three oriented-box sweeps for each movement interval to cover the previous shaft, rotation, and translation. It merges duplicate actors before applying once-per-unit, own-side, and custom melee view-cone rules. The cone uses authored vertical and horizontal angles independent of the rendered lens.
2. **Select physical contacts.** Ordinary down-lights prefer a dedicated aim target within `2.85 m` and defer other overlaps until that target is lost or the window ends. An aim preference still requires a sweep overlap. The heavies use the broad sweep path. Authored damage windows are left down `0.30–0.45 s`, right down `0.35–0.53 s`, left heavy `0.30–0.50 s`, and right heavy `0.35–0.50 s`. Those windows belong to the audited actions.
3. **Spend the cleave budget.** Damage and stagger have independent budgets derived from the effective cleave power and profile. For each unit the prior accumulated mass gates these outcomes, then the target's effective mass is added. The sweep tests enemy count and accumulated mass against the larger of the damage and stagger thresholds. An AI shield block uses block mass and an extra `3` to test the stop. AI shield blocks and hero guards also add that `3` to the accumulated mass. Applicable armor can stop an ordinary light. The two heavy actions set `slide_armour_hit`, so an armored target can be cleaved if its mass and the remaining budget permit it. A heavy can still stop on a high-mass target.
4. **Handle world contact.** The installed world-contact branch also tests the point against the fixed melee view. It must sit in front of aim, within 57.775° of yaw and 60° of elevation in either direction. Elevation uses horizontal distance to the point, including its lateral offset. A nondamageable surface in the inn can abort the swing. In ordinary mission geometry the same branch can present a surface effect while the swing runs. Damageable network props default to stopping when melee damage is allowed, with a `weapon_hit_through` override. Damageable level objects use their own damage path with the ordinary heavy camera event when configured. Material mapping selects sound, particles and decals. The stop decision and first-person event come from the contact and action branches.
5. **Choose first-person feedback.** On a stop, the generic selector tries an action's kill-specific reaction, then a non-head armor-category-2 reaction, then a shield reaction, then its generic hit reaction. The inspected hammer lights and heavies use `attack_hit` for the generic reaction. Both heavies also supply an ordinary, non-stopping contact shake `hit_left_shake` or `hit_right_shake`. The stopping event replaces that ordinary shake in the selector. The verified stop ends sweep processing and transitions the pose immediately.

The controller resolves `attack_hit` from each supported swing as follows.

| Source swing direction | Attack-layer reaction state | Resource | Clip duration at rate 1 |
| --- | ---: | --- | ---: |
| Left lateral or heavy | 6 | `2266E14A8B4BFFCC` | 0.967 s |
| Right lateral or heavy | 5 | `62598D94A84E61D6` | 0.967 s |
| Left down | 18 | `D04BF62B5C79AABD` | 1.600 s |
| Right down | 11 | `102772F4D353AF2A` | 1.283 s |

The `attack_hit` edges use a serialized blend time of `0.0 s`. These are full weapon, arm, and camera poses. They retain follow-up edges and otherwise blend toward idle over `0.30 s` on `attack_finished`. The ordinary heavy shake is a separate camera-only additive layer. Left is resource `34303E6EF0C56A45` and right is `AA1F421EFC3E4D4C`. Sampling the authored local deltas at 240 Hz on the canonical rig found about `4.2°` of opposing yaw at `29 ms`, a roll reversal by about `85 ms`, and a smaller yaw pulse around `120 ms`. Camera translation stayed below `0.53 mm`. The camera motion settings modify the additive mask weight. Exact in-game frames depend on the native layer evaluation, settings and accepted input timing.

The hard-stop camera tracks differ in both axes and timing. In raw 240 Hz clip samples about `33 ms` after the first frame, the lateral reactions rotate `+0.89°` and `−1.68°` in yaw for left and right respectively. Their pitch changes by less than `0.2°`. Both downcut reactions already pitch downward by about `4.1–4.3°` and roll by about `2.3–2.4°` with yaw near zero. By `125 ms` both downcuts reverse into upward pitch and about `−5°` of roll. The lateral reactions have different pitch and roll curves on each side. These are camera-local deltas against each reaction's first frame. Material sound and effects are selected separately from the controller's hard-stop camera pose.

The weapon drops as well. With the Empire hammer identity-mounted to its right socket, the raw head-centre proxy moves from 15 cm above the animated eye to 22 cm below it within about 33 ms for the left downcut. The right moves from 1 cm above to 43 cm below. With the eye held at the reaction's first frame, the head is still 30 cm and 51 cm below that eye at 33 ms. This measurement isolates an authored weapon pose change from camera shake. The inn branch also uses 65% of the normal sweep reach and one quarter of its width with no downward sweep offset. Those are source behaviors. godot_rpg_game uses its own cut-specific catch and geometry rules.

The retained strict `action_sweep.lua` in `hammer-remaining-attacks-20e08090b5/evidence/lua/sources` exposes the window and cast at lines 348–437 and 611–734, target and world handling at 837–1139, and the first-person event selector at 1464–1487. The same bundle's controller report identifies the reaction states. The camera audit's `controller/vt2-hammer-camera-controller.json` provides the additive states and masks. The local sampled verification is at `%TEMP%/hearth_trace_vt2_impact_profiles.json`. These references establish the visible stop and recoil structure. A separate gameplay freeze duration and material-specific camera tuning remain unverified.

godot_rpg_game implements the three-pass sweep, precision deferral, independent cleave gates, and location-specific stop rules in its [live contact path](../combat/combat-and-player.md#two-handed-mace-contacts). It samples its own weapon joints and enemy capsules with Godot physics. The installed source uses baked collision poses, body hit zones, and a two-update offset in its action post-update path. godot_rpg_game keeps its authored action clock, local collision shapes, and direction-specific rebound. Training offers full-reach practice and a narrower Refuge profile. Compare matching targets, surfaces, and action phases when validating the two engines.

### Hammer movement during a swing

The installed ordinary 2H hammer template schedules movement multipliers on the attacking player. Holding a charge supplies a `0.2` target, approached over `1.0 s` by the charging buff. Both heavy releases supply a `1.4` target for the first `0.20 s` of the release action. The fast movement buff eases into that target over `0.01 s`. The ordinary audited light actions schedule `0.4` at entry for `0.20 s`, `1.4` from `0.20 s` for `0.35 s`, and another `0.4` from `0.50 s` for `0.80 s`. The last two windows overlap for `0.05 s`. The scheduler adds each duration to its own start. On removal a return buff can ease the departing contribution back toward `1.0` over `0.20 s`. Multipliers can overlap on the same movement setting, and locomotion response, collision and accepted input determine actual travel.

The multiplier acts on the hero's movement settings and the walking code uses the requested movement direction. A held forward input can produce a short forward surge. The ordinary hammer's sweep applies its explicit knockback velocity to the target. The decoded first-person heavy release and charge samples shift `camera_node` relative to the rig root by at most about `0.53 mm`, so the named tracks supply visible rotation and negligible translation. The in-game recording has no movement-input telemetry. It cannot establish how much of a particular surge is due to the player's input.

Read `2h_hammers.strict.lua` around lines 15–20, 203–210, 350–357 and 495–515 in the retained hammer Lua bundle. `ActionUtils.init_action_buff_data` and `update_action_buff_data` establish the action clock and external multiplier. The installed `buff_extension.strict.lua`, `buff_templates.strict.lua`, and the reviewed movement functions in the partially recovered `buff_function_templates` confirm the multiplier and the settings it updates. The extracted files are under `%TEMP%/hearth-vt2-installed-hammer-movement-audit`.

In godot_rpg_game, the [player movement loop](../../game/scenes/player/player.gd) adapts the `1.40×` move speed target to the retimed mace clips. The shorter charge-to-impact transition opens the heavy surge from release to `Trace Start`. A light briefly braces and builds speed before `Impact`. Both fade to ordinary movement by `Trace End`, or end the boost early on a hard stop. See [player movement](../combat/combat-and-player.md#player-input-movement-and-aiming) for the runtime contract and verification.

## Use Ghidra for a native engine question

1. Start a local non-shared analysis project and record the tool version, Steam build, binary SHA-256, architecture, and image base. Import the executable or DLL that owns the suspected native behavior. The audited installation has `binaries/vermintide2.exe`. Use Ghidra's detected PE architecture and confirm it in the import summary. Start with CodeBrowser Auto-Analyze. [Ghidra's official CodeBrowser guide](https://ghidra.re/ghidra_docs/GhidraClass/Beginner/Introduction_to_Ghidra_Student_Guide.html)
2. Start with a known engine API or a string from the script or resource side of the investigation. Inspect string and import cross-references, find the script registration or native entry point, and trace the relevant arguments into the function that applies the behavior. If expected references are absent, continue through verified callers, tables, or resource identifiers and record where the connection runs out.
3. Cross-check the decompiler against the Listing and calling conventions. Verify field offsets, widths, branch conditions, and matrix order at call sites. Use labels and signatures that distinguish confirmed identifiers from inferred meanings. Save addresses as RVAs alongside the binary hash so another review can resolve the same function after rebasing. Record the assembly and pseudocode facts that support the specific verified behavior.
4. Challenge a likely explanation with a resource or sample where the behaviors differ. For example, verify both a full-weight camera state and a zero-camera recovery mask when investigating native blending. If the behavior depends on live input, native constraints, or multiple layers, identify what the static result establishes and capture the corresponding gameplay separately.

### Reuse the local native analysis

The retained project is under `%TEMP%/hearth-ranged-references-fe49fb18a34448b88f253aa5bc4627a9/vermintide-projects/vermintide.gpr`. The recorded import used Ghidra `12.0.4` and Java `21.0.8` for `binaries/vermintide2.exe`, PE language `x86:LE:64:default:windows`, SHA-256 `F2D8A65B68478437164382F891A8AC2D579ECA791E340A73E2E5D243D9822BA9`. `vermintide.log` shows a successful import and save after the 45-second analysis budget expired. `vermintide-trace2.log` shows that `TraceRangedReferences.java` found Lua bridge imports, including `luaL_loadbuffer` and `lua_pcall`, and decompiled six candidate functions. These establish an engine-to-Lua investigation route. The native animation evaluator remains unresolved. Later attack- and lens-related searches that reported zero cross-references remain leads rather than behavior evidence.

The following headless replay was verified with Ghidra `12.2` and Temurin `25.0.5.1+2`. It matched all six function addresses and reported that changes to the original project file were discarded. The log captures selected Lua calls from the decompilation. For a different program or build, import and analyze that program in its own project first.

```powershell
$native = Join-Path $env:TEMP 'hearth-ranged-references-fe49fb18a34448b88f253aa5bc4627a9'
$toolchain = 'C:/Users/Drako/Documents/codex/2026-11-20/i-h/work/toolchain'
$ghidra = Join-Path $toolchain 'ghidra_12.2_PUBLIC'
$projects = Join-Path $native 'vermintide-projects'
$scripts = Join-Path $native 'trace_scripts'
$replayLog = Join-Path $env:TEMP 'hearth_ghidra_12_2_bridge_replay.log'
$jdk = Join-Path $toolchain 'jdk-25.0.5.1+2'
if (!(Test-Path -LiteralPath "$jdk/bin/java.exe")) { throw 'Ghidra JDK is missing.' }
$previousJavaHome = $env:JAVA_HOME
try {
    $env:JAVA_HOME = $jdk
    & "$ghidra/support/analyzeHeadless.bat" $projects vermintide -process vermintide2.exe -readOnly -noanalysis -scriptPath $scripts -postScript TraceRangedReferences.java vermintide -log $replayLog
    if ($LASTEXITCODE -ne 0) { throw 'Headless Ghidra replay failed.' }
} finally {
    $env:JAVA_HOME = $previousJavaHome
}
rg -n 'TRACE_DECOMP|REPORT: Discarding changes' $replayLog
```

Use a fresh log path for repeated runs. Keep the retained project and original logs available for comparison, and record the Ghidra and JDK versions for each new run.

## Four weapon family reference

The installed base first-person action templates for Steam build `25901688` resolve through the controllers below. The light routes and heavy gates come from the action scripts. The idle, wind-up, and release states were checked against the compiled controllers and clip headers. The seconds are nominal unbuffed source input gates.

| Weapon family | Controller | Base idle resource | Ordinary light route | Heavy release | Manual heavy / held auto-release |
| --- | --- | --- | --- | --- | --- |
| Standard two-handed sword | `51C76F50276A62D2` | `5F45037F0CBED0B4` | Alternating diagonals | Alternating broad diagonal cuts | 0.65 s / 1.20 s |
| One-handed hammer | `8F91DB70EC8D28C3` | `E99B9967CF5512C6` | Three diagonals, then descending right | Alternating short descending strikes | 0.50 s / 1.20 s |
| One-handed axe | `9FBB627DE3F85AEC` | `E99B9967CF5512C6` | Two diagonals, then a lateral cut | Alternating short descending strikes | 0.50 s / 1.20 s |
| One-handed sword | `090C65D7A6825616` | `E99B9967CF5512C6` | Left diagonal, right lateral, overhead | Alternating broad lateral cuts | 0.55 s opener (0.65 s on one continuation) / 1.00 s |

| Weapon family | Opening charge resource | Heavy release resources | Ordinary light resources in chain order |
| --- | --- | --- | --- |
| Standard two-handed sword | `908E09AEB2F26A4D` | `4613F7B728A0DF26`, `9BA5AA09346ACDDA` | `3D98656588A1A797`, `8A916C44CA0D67F8` |
| One-handed hammer | `77D9059002365270` | `6ED86B51550FEA45`, `2732548CC75B123E` | `A787BBD8F125E3C2`, `AC02B79A8915BEF1`, `D3E3DB526B248783`, `04684E440B5810BD` |
| One-handed axe | `77D9059002365270` | `6ED86B51550FEA45`, `2732548CC75B123E` | `A787BBD8F125E3C2`, `AC02B79A8915BEF1`, `4C585B45BCF4BAC0` |
| One-handed sword | `9AF237C746F6B4F3` | `85F5A9F86A2B4143`, `99A14F35C9D84282` | `A787BBD8F125E3C2`, `0C22F4D5AD803C21`, `1616BA961C5C53EB` |

The charge state's asset duration and the input gate are separate. The action can move from a partially played wind-up into its release with an overlapping blend. These are base-template findings. Live state weights, buffed action speeds, and variant routes were outside this check. Local `%TEMP%/hearth-vt2-four-weapon-readback-0952e4e4/` holds the script and controller summaries and the controller metadata. The [godot_rpg_game family scenes](../combat/combat-and-player.md#greatsword-one-handed-mace-axe-and-sword) own the original posing, stage counts, and timing used in the Training Ground.

The installed `AttachmentNodeLinking` table maps `j_rightweaponattach` to weapon node `0` for the first-person wielded two-handed sword and the three right-hand one-handed weapons. The equipment script calls `World.link_unit` with the source and target node indices. For an equipped pose comparison, use the selected item's compiled weapon unit, its node-zero bind, the animated weapon joint, and the actual hand joint.

The compiled attack controllers resolve eligible `attack_hit` events to direction-specific reactions. The inspected reaction edges enter immediately and return on `attack_finished` with a 0.20 s blend. The base hammer heavies explicitly choose `attack_hit` on armor and shield contacts and use `shake_hit` for ordinary hit feedback. The installed sweep has separate policies for solid terrain in the inn and in missions. godot_rpg_game uses the authored impact gate and its own contact-pose rebound for these four families.

### Camera-relative placement and solid-contact audit

For the placement comparison, sample `camera_node` (scene node 175), `j_righthand` (8) and `j_rightweaponattach` (9) on the canonical first-person rig. Express source joints in the animated camera frame and use the same right-handed metres and `-Z` forward convention for the equipped godot_rpg_game rig. The hand joint and weapon link are distinct. These are isolated clip landmarks. The runtime controller can add crossfades, camera layers, and other offsets.

The Ghidra 12.2 replay followed `World.link_unit` on the classic executable listed above. The registration owner at RVA `0x16E370` binds the closure at `0x167A20`. That wrapper consumes the world, child unit and optional node, and parent unit and optional node. The validated world link at `0x232020` reaches `0x07EC10`, where the Listing shows identity axes, zero translation, and unit scale written into the linked child node's local slot. The link stores the external parent node and marks the transform dirty. The independently decompiled `Unit.local_pose` reads those axes and scale slots. The installed `boot.lua` sets the Lua index offset to zero, which is also the value consumed by the wrapper under normal bootstrap. With the installed equipment map, the weapon snaps at identity under `j_rightweaponattach`. The original mesh and its internal transforms determine where the blade, grip, or head falls around that anchor. Registration, decompilation, Listing, and bootstrap readbacks are in `%TEMP%/hearth-vt2-placement-native-20261127/`.

| Equipped family | Source ready right wrist, metres XYZ | godot_rpg_game ready wrist guide, metres XYZ | Significant placement or path difference |
| --- | --- | --- | --- |
| Empire two-handed sword / Vigil Greatsword | `(0.324, -0.187, -0.406)` | `(0.350, -0.458, -0.602)` | Source blade rises 77° and aims slightly aft. Vigil rises 48° and aims forward. The first cut goes right to left in the source and left to right in godot_rpg_game. The second goes right and down in the source and left and up locally. |
| Empire mace / Pilgrim Cudgel | `(0.321, -0.267, -0.380)` | `(0.400, -0.620, -0.680)` | Source head retracts to or behind the eye before the light cut. The local head is already extended at its first trace. The sampled first light head arc is about 2.97 m in the source and 1.28 m locally, over each attack's own active window. |
| Dwarf axe / Grave Hatchet | `(0.321, -0.267, -0.380)` | `(0.360, -0.455, -0.650)` | The local head is about 37 cm farther forward in ready. The first two slashes travel in opposite directions to their native counterparts. The third local cut is near vertical and the native third is mainly lateral. |
| Empire one-handed sword / previous Oath Blade stance | `(0.321, -0.267, -0.380)` | `(0.445, -0.518, -0.584)` | The source and previous ready blade tips were `(0.536, 0.482, -0.462)` and `(0.239, 0.156, -1.062)` m. The first source slash retracts, extends, and drops about 1.39 m across its active window. The previous local cut started forward and dropped about 0.38 m. The second source slash retracts through the cut while the previous one rose and extended. See the [current one-handed sword chain](../combat/combat-and-player.md#greatsword-one-handed-mace-axe-and-sword). |

The source Empire sword and greatsword blades run along local `+Y` and are broad along `Z`. The Oath Blade and Vigil Greatsword are broad along `X`. Calibrate the mounted edge and grip separately before comparing the motions. On the Grave Hatchet, the present `TraceTip` is about 0.128 m above its highest cutting cheek after the scene scale. Compare the actual mesh against both trace endpoints before tuning solid feedback.

At 120 Hz the isolated native light camera channel also varies. The common one-handed diagonal opener spans about 6.5° of yaw and 2.9° of pitch across the clip relative to common idle. godot_rpg_game's [authored swing camera path](../../game/scenes/player/weapon_view.gd) samples original `CameraMotion` key tracks on the maul, greatsword, one-handed mace, axe, sword, and flail. Compare mount paths and use gameplay aim as the fixed frame when authoring the view motion.

At a flat wall 0.89 m ahead of the camera, all 20 single-weapon attacks in the baseline before the one-handed sword revision fired at their authored impact gate. At that same frame the authored striking segments were 0.398–0.646 m from the reported face point, with no physical-box overlap. The current [solid sweep](../../game/scenes/player/melee_sweep.gd) can accept an occluding near-face ray to a buried blade. Its [rebound sampler](../../game/scenes/player/mace_rebound.gd) fits the render rig in front of that face. The previous [fixture](../../game/tests/weapon_family_animation.gd) verifies the gate and return, so contact coincidence needs a separate check. All 20 equipped baseline animations returned `Terrain Start = Impact` through `AttackAnimation.read()`. In paired mode the single-weapon gate is bypassed. The Oath Blade and dagger fixture can still stop before its authored paired impact.

The closer wall at 0.35 m also triggered all 20 stops. A 720 Hz authored-pose scan found zero compact-weapon overlaps from `Trace Start` through the reported stop in every case. Keep this fixture alongside the farther wall or pillar hit to distinguish a real sweep from a delayed occlusion report.

In the installed source, solid terrain can terminate the swing within its active window in the inn and normally plays a material effect without aborting in missions. The first-person rig root transforms a separately baked collision sweep during those actions, and the action chooses the stop event and clip. Compare the rendered strike and collision proxy as separate poses in the same reference frame.

Placement readbacks live in `%TEMP%/hearth-vt2-greatsword-placement-audit/`, `%TEMP%/hearth-1h-mace-placement-audit/`, `%TEMP%/hearth-axe-placement-compare.txt`, and `%TEMP%/hearth-1h-sword-placement-20261127/`. The contact measurements are in `%TEMP%/hearth-placement-solid-geometry.csv` and `%TEMP%/hearth-placement-solid-gate-gap.csv`. Camera channel ranges are in `%TEMP%/hearth-vt2-placement-camera-summary.json`.

### One-handed sword cadence

The audited Empire one-handed sword (`es_1h_sword`) ordinarily chains left diagonal, right lateral, and overhead lights. Its guarded push can feed a right diagonal. The compiled first-person graph also contains lateral left and heavy down variants. The [Oath Blade](../combat/combat-and-player.md#greatsword-one-handed-mace-axe-and-sword) uses its own four-light sequence and three heavy directions. Calibrate each cut against the matching source action where one exists.

| Installed action | Contact after release at ordinary rate | Next press gate after release |
| --- | --- | --- |
| Left diagonal light | 0.358–0.471 s | 0.452 s |
| Right lateral light | 0.344–0.452 s | 0.452 s |
| Overhead light | 0.389–0.481 s | 0.614 s |
| Right diagonal after a guarded push | 0.344–0.452 s | 0.452 s |
| Lateral heavy | 0.150–0.300 s | 0.500 s, subject to the release latch |

These times come from the installed action windows and their playback rates. The controller uses 0.15 s light blends, 0.20 s charge blends, and 0.05 s heavy release blends. See [Measuring a light-to-heavy input](#measuring-a-light-to-heavy-input) for the order the selector uses to consume these edges.

For the installed evidence, consult the strict action readback in `%TEMP%/hearth-vt2-four-weapon-readback-0952e4e4/1h_swords.strict.lua` and the compiled-state summary in `%TEMP%/hearth-vt2-sword-cadence-read.txt`. Verify the target against a real Training Ground tap sequence and a held follow-up. Check contact onset, the outgoing follow-through, and the arm and camera transitions as separate observations.

#### Measuring a light-to-heavy input

Use two elapsed times in a recording. The first starts when the light releases and governs when the next press can be accepted. The second starts when the next charge is accepted and governs the type and timing of its release. Holding during the first clock supplies a live hold at the link. The charge starts at age zero when the link opens.

| Installed sequence | Accepted action and nominal timing at ordinary rate |
| --- | --- |
| Light 1 releases, then a fresh LMB press arrives | `light_attack_left` can consume the press from 0.48 through 1.20 action seconds. Its rate of 1.0625 puts that window at about 0.452–1.129 s after the light begins. The directional row enters `default_right` and takes precedence over the later neutral opener. |
| Button is already up at the link, or is released in the first 0.30 s of accepted right charge | An already-up buffered press is converted to a buffered release. The short release selects `light_attack_right`. |
| Button is released after 0.30 s and before 0.55 s of accepted right charge | The release can stay buffered until 0.55 s and select `heavy_attack_right`. At or after 0.55 s an eligible release can select heavy immediately. |
| Button stays held | The ordered hold blocker covers 0.50–1.00 s and takes precedence over the 0.85 s automatic row. Heavy starts after the blocker opens. |
| Light 2 links to the native left charge | The directional link starts at about 0.452 s after the light begins. The next charge uses a 0.35 s early-light cutoff and 0.65 s heavy-release gate. |

The data is from Steam build `25901688`. The strict readback and hashes are in `%TEMP%/hearth-vt2-native-input-audit-20261128/` and `%TEMP%/hearth-vt2-input-action-audit-20261128/`. The reference times are source-derived and subject to runtime input polling and attack-speed modifiers. The first-light controller route blends into the right wind-up over 0.20 s, then blends into its right heavy over 0.05 s or its right light over 0.15 s. The natural recovery animation can also link to the next charge while the outgoing action is still live.

Follow these owners for the wider input behavior.

| Layer | Verified behavior and installed readback |
| --- | --- |
| Device and context | `controller_settings.strict.lua:11–39` maps LMB press, hold, and release separately. `input_manager.strict.lua:680–768` reads device state and clears consumption per update. `input_service.strict.lua:48–125` resolves mapping, filtering, and block state. `player_input_extension.strict.lua:140–154` handles context, focus, and the overlay. Standing, walking, and dodging feed the same weapon selector. |
| Edge memory | The input extension stores a single active key/value and timer plus a staged candidate. Ordinary memory defaults to 0.50 s and priority memory to 1.00 s of game updates, independent of attack tempo. Normal LMB press and release share a default 0.10 s repeat interval. Hold is read live. A qualifying priority input such as wield can replace normal memory and survive an ordinary clear. See `player_input_extension.strict.lua:71–102,281–365` and `default_user_settings.strict.lua`. |
| Action selection | The state helper observes an edge even when its timed row is still closed. It checks rows in order with per-row time, hold, release latch, conditions, and cooldown. It consumes or retains the buffer on a selected transition according to the row flags. `player_character_state_helper.strict.lua:747–768,935–1157` and `weapon_unit_extension.strict.lua:530–585,887–901` show both clocks. Selected career branches, guard, and wield have their own routes. |
| Continuation and interruption | The sword's first and second lights require a remembered press or a new press to chain. The third light and some heavies explicitly check live hold, and heavy continuations can require a button-up latch. After the current action ends, eligible defaults can start from live hold. A contact can abort the sweep and play a reaction while the original gameplay action keeps polling. The stunned state has a separate input path on exit and wield can force-clear the buffer. See `1h_swords.strict.lua:210–247,354–391,498–524,630–652,773–796,1090–1135`, `player_character_state_stunned.strict.lua:215–229`, and the installed sweep and wield readbacks. |

The [godot_rpg_game solo sword](../combat/combat-and-player.md#greatsword-one-handed-mace-axe-and-sword) retains released inputs in the gap after a linked charge's early-light cutoff. It uses its authored trace-safe link and Heavy Ready markers, and retains its Mana, heavy cooldown, guard cancellation, and one attack per held press rules. This release gap applies to linked charges. The installed ordinary sword melee routes make availability an action-state decision without a comparable Mana or global heavy cooldown.

[Player input in godot_rpg_game](../../game/scenes/player/player.gd) also has a 0.22 s light buffer for the legacy path. Its generic press handler tests the opening gate before recording a press. That can drop a press made early in the outgoing action. The solo sword, 2H mace light, and paired dagger routes already have family-specific follow-up logic. Ordinary combat resets clear local buffered input on pause or disable, and guard and stun cancel the active attack. These paths use local cancellation and ordered checks. The installed game has its own priority/wield arbitration, per-state hold and release rows, and post-stun input rules as traced above.

### Ordinary one-handed flail

The installed Saltzpyre base `es_1h_flail` selects `wpn_emp_flail_01_t1` and `one_handed_flail_template_1`. The first-person controller is `F3276C9CD009D325`. The table follows the installed Lua action chain into its compiled states. The listed windows are authored action seconds before rate scaling.

| Ordinary route | Event | Clip resource | Damage window |
| --- | --- | --- | --- |
| Light 1 | `attack_swing_left_diagonal` | `7EB1749210AD44C3` | 0.40–0.48 s |
| Light 2 | `attack_swing_right_diagonal` | `A0F1C26706625D70` | 0.44–0.54 s |
| Light 3 | `attack_swing_down` | `0F1691495EA74BDA` | 0.38–0.52 s |
| Light 4 | `attack_swing_down_right` | `2E60590F28F399B9` | 0.31–0.40 s |
| Heavy 1 | `attack_swing_left` | `42F4AFD37CF1277C` | 0.37–0.53 s |
| Heavy 2 | `attack_swing_heavy_left` | `818F711F601D39F1` | 0.37–0.53 s |

Light four wraps to the opener. In the installed action chain, slots one, three, and four load the level left heavy, which leads to slot two. Slot two loads the rising left heavy, which returns to the opener. The separate guarded push follow-up emits `attack_swing_right`. The source charge routes reach their nominal release-eligible phases about 0.8 s after press on both paths. The hold action precedes the automatic release fallback. Exact live timing depends on action updates and buffering.

The compiled first-person controller loops `heavy_swing_charge` (`4F8D9CB288EC82A0`, state 6) for the level route and `heavy_swing_charge_up` (`D36C356A17A5B68F`, state 7) for the rising route. Both resources run 0.8333 s on disk and the states play at `attack_speed × 1.25`, giving a nominal 0.667 s cycle at default speed. The level head makes a nearly horizontal orbit. The rising loop follows a different fore-and-aft path. Their heavy releases can interrupt the loop, with controller blend times of 0.30 s and 0.15 s respectively. godot_rpg_game uses one original horizontal loop for both solo heavies and blends into the selected release by its authored `Trace Start`.

The same controller includes dormant `attack_swing_charge_down` (state 14, `heavy_swing_charge_down`, resource `655C90879FBB48CC`) and `attack_swing_heavy_down` (state 13, `heavy_swing_down`, resource `9A2B60F66D5427A2`). The equipped action template emits neither event. The 0.667 s charge loops through a steep orbit in front of the right hand. In the isolated 1.25 s release, the head drops about 1.86 m from the apex to its low point with 0.06 m of net sideways travel. Its peak downward speed is near source time 0.44 s. These are motion landmarks. The dormant route has no scripted input or damage window. godot_rpg_game keeps its common side spin on combo slot three and uses an original overhead release with its own contact markers after two taps.

The [native identity link](#camera-relative-placement-and-solid-contact-audit) maps the weapon root to `j_rightweaponattach`. The installed first-person flail links `j_link_01` through `j_link_10` individually to the matching animated rig joints. The inspected canonical rig and weapon units contain no physics actors or joints, and the compiled strikes have authored rotation tracks on all ten links. The source damage shape uses a separate baked sweep. godot_rpg_game uses its own authored strike guide with a six-link gravity solver for the loose chain during movement. Retained installed readback is in `%TEMP%/hearth-vt2-flail-fce3d93b/readback.md`.

### Wood Elf dual daggers

The installed `dual_wield_daggers` action template and first-person controller `DF81B0E527E35147` define the ordinary paired route. The stationary layer-0 default is `E1B5CF6B0D02C436`. Equipment links the same `wpn_we_dagger_01_t1` unit's identity root independently to the right and left weapon sockets. At neutral time zero, the camera-relative mount origins in metres are `(0.221, −0.095, −0.386)` on the right and `(−0.137, −0.150, −0.394)` on the left. The right blade points down and out. The left blade points mostly outward and forward. The actual wrist positions are `(0.266, −0.089, −0.340)` and `(−0.160, −0.165, −0.320)`. Frame the two original godot_rpg_game daggers and their sleeves against those landmarks.

| Route | Striking hand | Installed event | Clip resource | Authored action contact seconds |
| --- | --- | --- | --- | --- |
| Light 1, rising left | Right | `attack_swing_left` | `211A2A177213F86A` | 0.20–0.32 |
| Light 2, rising right | Left | `attack_swing_right` | `DDD093EF2E59DC03` | 0.27–0.37 |
| Light 3, cross to the left | Left | `attack_swing_down_left` | `868E7CD999355219` | 0.22–0.33 |
| Light 4, cross to the right | Right | `attack_swing_down_right` | `2A06499E6DFA1AE8` | 0.27–0.42 |
| Heavy 1, down sweep | Both | `attack_swing_heavy` | `4B8B7FCC6D9FCED2` | 0.15–0.27 |
| Heavy 2, forward puncture | Both | `attack_swing_heavy_down` | `9CFB6C94FBE2B181` | 0.15–0.27 |

In the isolated clips, the third and fourth blade tips rise through the active diagonal even though their controller events contain `down`. The first heavy moves down from a high chamber. The second moves forward with the right dagger leading. Normal wind-ups from the light chain can all release Heavy 1. Its accepted follow-up enters the stab charge pose. An early release there selects Light 1. Heavy 2 resets the chain. At default rate, manual eligibility and held auto-release are around 0.50 s and 1.00 s for the opener, and 0.253 s and 0.842 s for the puncture. The authored damage windows above are measured in action time. The installed light actions scale that time by `1.425`, `1.33`, `1.425`, and `1.4725` in order. Both heavy actions start an independent sweep for each weapon. The installed action, controller, and camera-relative samples are retained in `%TEMP%/hearth-vt2-dual-daggers-b8c70/readback.md` and `dagger-motion-summary.json`. godot_rpg_game uses original authored animations and its own weapon tempo, buffering, and contact rules for the [matching routes](../combat/combat-and-player.md#paired-daggers).

## Find the retained evidence

Local motion investigations live under `D:/_GAME_ART/Vermintide2/motion_references/` on this workstation. Look for each investigation's `readback.json` for paths, observations, and evidence limits.

- `hammer-camera-tracks-23c91a58fd` contains the idle, left charge, left release, cadence, and native hammer mount evidence. Its `camera-motion-audit-20261125-c47fc1bab9` subdirectory includes `readback.json`, `camera-local-deltas240.json`, and the camera layer, mask, and video comparisons.
- `hammer-remaining-attacks-20e08090b5` contains the right heavies and four light references, the installed Lua evidence in `evidence/lua/report.json`, and the decoded controller in `evidence/controller/report.json`. Its `analysis` directory has dense joint samples and comparison tables. The retained controller script also exists at `%TEMP%/hammer-remaining-controller/inspect_controller.py`.
- `hammer-light-discrepancy-20261125-a67696535d` contains the matched light phase, actual wrist, head proxy, target trace, and game footage comparisons.

Record the title, item and variant, evidence path and hashes, tool versions, findings, and uncertainty in the local review so a later investigation can retrace the chain. Keep extracted resources, decompiled files, Ghidra databases, and capture bundles outside Git. Use the linked godot_rpg_game guide to author and verify the target motions on our own weapon and rig.
