TOAST TYCOON / Kitchen & Cafe Expansion V2
14 new asset groups, 7 individual ingredient GLBs (derived from the ingredient set).
Open Blender > File > Import > glTF 2.0, then select Toast_Tycoon_Expansion.glb.
The individual numbered GLBs can be imported separately. The files use glTF Y-up, which Blender converts to Z-up.
To save a native .blend: File > Save As. Alternatively, run Create_Blend.py in Blender or from the Mac Terminal:
/Applications/Blender.app/Contents/MacOS/Blender -b --python /path/to/Create_Blend.py
The script imports the collection, sets per-part origins and groups meshes under roots, adds a studio and saves the .blend next to the script.
The models and rendered PNGs were generated from real mesh geometry. No native .blend was generated in this environment; the Blender script has not been run here.
Static meshes only: animations, collision, physics, and Roblox interaction scripts are not included. Sink/toaster openings are stylized. Optimize and group the geometry for in-game use.
