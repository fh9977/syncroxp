# Factory van models

These are self-contained glTF 2.0 files exported from the two assembled **Garage** models in The Syncro Experience 1.34. Each includes the body, four wheels, materials and embedded textures. You can open either file directly in Blender or a glTF viewer.

| Model | Factory engine | Wheel centre height | Materials | Textures | Triangles including four wheels |
| --- | --- | ---: | ---: | ---: | ---: |
| [The O.G. · blue](the-og-blue.glb) | 1.9 TDI AFN | 343.34 mm | 5 | 1 | 136,018 |
| [Jagdwagen · green](jagdwagen-green.glb) | 1.6 TD JX | 359.20 mm | 19 | 10 | 139,664 |

## Where the shapes come from

The blue van retains a historical asset name. In the Android build, `res://van/Jagdwagen.glb` resolves to the **blue** packed scene. The **green** van comes from `res://van/Green.scn`. The filenames above follow the current Garage names.

Godot 4.5.1 assembled each model with its factory [specification](../game/spec.gd) and the showroom branch of [Coachwork.build](../game/coachwork.gd). The exports retain the showroom finish, tyre scaling, hub positions and parked brake lights. They omit the turntable, lighting rig, race shadow proxies and game logic. The four wheel nodes share one mesh and can rotate independently. The blue van uses a high-quality JPEG at the original 4,096 × 4,096 resolution to keep its download small. Its geometry, UVs and material settings are unchanged.

## Editing and reimporting

- Keep the model in metres, with **+Y up** and the nose facing **−Z**. The origin is on the ground midway between the axles. Track measures 1.570 m and wheelbase measures 2.455 m.
- Keep `Body` and the four wheel names `FL`, `FR`, `RL`, `RR`. Left and right refer to the driver's view looking forward. Place each wheel's pivot at its hub. The right wheels are rotated 180° around Y.
- Export a binary GLB with all resources embedded. [Fleet.preflight](../game/fleet.gd) accepts up to 48 MiB. Preserve vertex colours and UV coordinates when editing.
- To try an edited model, browse to its factory counterpart in **Garage**, select **Create New Van**, tap the van, choose the GLB, check the wheel settings, then choose **Save Van** and **Use Van**. The factory profile supplies the engine and gearing. A GLB only supplies the visuals.

The files preserve the original 24 mm body offset. The custom importer adds its own offset, so the shell sits about 24 mm higher when loaded as a custom van. To match the factory body height, set the `Body` node's local Y translation to zero in glTF coordinates before reimporting an edited copy. Leave the hub positions unchanged.

Both exports were opened and rendered in Blender 4.3.2. Godot checks compared the part dimensions, surface names, base colours and triangle counts with the factory models, then saved and reloaded both as custom vans with four recognised hubs each.
