# Spider rig authoring

Use the [Spider Base Rig](spider_base_rig.blend) revision **1.0.0** for a spider with eight legs and similar articulation. The Blender 4.2 library contains the neutral **Spider Rig** Collection, its 59 deform bones, control shapes, embedded rig tools, and two reusable movement Actions. The Black Widow fit mesh belongs to the local review scene. Each creature owns its fitted copy, skin weights, and game export.

## Append the template

1. In the new creature's Blender file, use **File → Append → Collection → Spider Rig**. Fit the joints, poles and ground contacts to the new mesh before binding it.
2. Use **File → Append → Action** to add `Walk_Slow_Loop` and `Run_Loop`. Assign the desired Action to the appended armature in the Action Editor. Set the scene to **60 fps** and match the range for the selected loop.
3. Check each IK foot, body height with planted feet, and the skinned mesh during both cycles. Record the template revision used. Refit stride distance and floor contact when creature proportions change.

For the optional **Spider Rig** sidebar panel, open `Spider Rig UI.py` in Blender's Text Editor, review the project-owned script and use **Run Script**. `Spider Rig Guide` is the embedded control reference.

Verified in Blender 4.2.1 by reopening the library and appending the Collection into a blank scene. Both texts followed the Collection. The two separately appended Actions evaluated on the rig and returned to their starting pose at the final key.

## Controls and fit

- `CTRL-root` sets the ground frame. The rig faces −Y, with +X to its left and +Z up. `CTRL-body` moves the thorax independently of the planted feet. `CTRL-abdomen` gives the rear body its own motion.
- `CTRL-foot.01.L` through `CTRL-foot.04.R` are numbered from front to back. Each foot has a `Foot Roll` control and an independent `CTRL-pole` to steer its bend plane. Use the root-space foot controls for planting and the coxa controls for adjustments at the thorax. Cyan marks the left side and orange the right.
- `CTRL-settings` exposes `Body Height`, `Abdomen Curl`, `Fang Spread` and `Palp Curl`. Key the pose controls in the Action Editor. Check the revealed joints and animator widgets at the source's intended scale and in its normal pose.

## Check the gait

`Walk_Slow_Loop` and `Run_Loop` are 60 fps in-place Actions. The last key duplicates the first pose. End playback one frame before the duplicate for continuous looping. For the Black Widow review mesh, the slow walk spans 80 frame intervals and the run 36. Their target travel is approximately 0.61 m and 0.84 m per cycle at that mesh's scale. Rescale travel and recheck reach after fitting a different creature.

Start with two interleaved contact groups, `L1 R2 L3 R4` and `R1 L2 R3 L4`. Give the slow walk a longer stance overlap and a small progression within each group. Tighten timing in the run and maintain independent control of each foot. Use footage of a widow on uneven ground for leg carriage, approximately 0:09–0:17. Use the level walk of a Texas brown tarantula for side views of the stance, approximately 0:32–0:39. The experimental running footage shows intact *Davus pentaloris* with annotated contacts at approximately 1:20–1:42. Gait timings vary with species, speed and terrain. [Missouri Department of Conservation black widow footage](https://mdc.mo.gov/sites/default/files/mo_nature/FG-0127_Black_widow_spider.mp4) · [KQED/PBS tarantula footage](https://www.pbs.org/video/tarantulas-take-hooking-up-to-the-next-level-udeghj/) · [Journal of Experimental Biology running footage](https://movie.biologists.com/video/10.1242/jeb.250243/video-1) · [Fast-running Hololena gait measurements](https://www.americanarachnology.org/journal-joa/joa-all-articles/article/download/arac-39-01-84.pdf/)

Inspect the thorax and abdomen carriage, separation of adjacent legs, and articulated tarsus contacts through lift and plant. Evaluate the skinned pad and claw below the foot control. During the planted phase, combine the in-place Action with nominal forward travel and compare each world-space contact against the starting footprint. Test at gameplay speed and in slow playback. Test the neutral fit, isolated foot motion, body height with planted feet, and root yaw before accepting a new mesh.

## Fit a different leg count

Keep the root, body and appendage controls and adapt one independent IK chain per leg. For a creature with six or ten legs, use three or five numbered pairs and tune their footfall phases as a new gait. Use support overlap, bend-plane tests and the silhouette to choose the phase offsets. The eight-leg Actions are authored against the eight-leg control names. They can provide body motion and timing reference when fitting a different leg count.
