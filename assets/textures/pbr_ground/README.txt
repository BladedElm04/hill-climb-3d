# Hill Climb 3D — Ground PBR texture pack

Four 1024x1024 material sets: dirt, grass, mud and rock.

Each set contains:
- `*_albedo.png`: base color
- `*_normal.png`: tangent-space normal map estimated from albedo luminance
- `*_roughness.png`: grayscale roughness map
- `*_height.png`: grayscale height estimate

Important: normal/height/roughness maps in this first pack are generated estimates, not scanned physical maps. They are intended as a usable first pass and should be visually tuned in Godot. The albedo source is AI-generated and edge-blended for tiling; inspect in-engine for residual repetition/seams.
