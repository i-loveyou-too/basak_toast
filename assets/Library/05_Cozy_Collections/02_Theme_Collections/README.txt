BASAK TOAST - Cozy Collection V4
4 themed GLB scenes and 29 individually exported decorative assets.

Blender: File > Import > glTF 2.0, select any GLB. Save As .blend.
The individual folder contains models centered horizontally with their base at Y=0 (glTF Y-up). The themed GLB files are presentation arrangements, not complete rooms. The PNG files are renders of these actual meshes, made with VTK, not Blender.

Roblox: use the individual GLB assets; set dimensions, pivot, collision proxy, functional attachments and gameplay separately. Menu board lines and badges are decorative placeholders; lamps, toaster and pickup station are visual models only. Display case has open shelves, no glass panes. No live game changes or Blender/Roblox import testing performed. Mobile mesh budgets and material batching still need optimization. The manifest lists triangle counts and bounding-box overlap candidates for each layout; no candidates found between asset groups, not a full collision test.

Source: build_v4.py uses mesh_base.py and Python numpy, trimesh and vtk. Run from the asset folder to regenerate the GLB files and PNG previews.
