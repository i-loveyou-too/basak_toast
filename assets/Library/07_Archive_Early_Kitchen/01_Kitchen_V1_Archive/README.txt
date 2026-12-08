BASAK TOAST — Kitchen asset prototype 01

1. Open Blender, File > Import > glTF 2.0 (.glb/.gltf), then select Basak_Kitchen_01.glb.
2. Use Material Preview (Z > M) to see the colors, and save as a .blend file.
3. Alternatively, keep Open_in_Blender.py next to the GLB and run in Terminal:
   /Applications/Blender.app/Contents/MacOS/Blender --background --python ~/Downloads/basak_kitchen/Open_in_Blender.py
   Adjust the path to the actual extracted folder. This generates a .blend beside the script, with asset collections and preview lights/camera. The script resets its Blender session, so use a new session or the background command.

Assets are an editable mesh prototype, not a tested Roblox drop-in replacement. Geometry includes a griddle, three hollow egg molds, board, three bread cooking states, square corn egg, ham, cheese, bacon, spatula, sauce bottle and butter. Materials are embedded in GLB. Dimensions and asset placement are illustrative; match existing game anchors and collision geometry before integrating. Decorative mesh details should be merged/optimized before upload to mobile Roblox. Preview is rendered from the actual exported geometry, using a separate renderer. Native Blender script has not been run in this environment.
