# Shellrazer meshes

Open Juvenile.blend or Adult.blend in Blender 5.1. Use material preview or rendered shading. The camera, floor, and PreviewBridges object are for review only.

## In-game integration

The Rojo project includes the Blender geometry as compact vertex and face streams in Shared.ShellrazerJuvenileGeometry and Shared.ShellrazerAdultGeometry. On the server, ShellrazerBake invokes ShellrazerMeshes, which bakes each EditableMesh into static DataModel content and immediately releases the editable allocation. The server replicates the complete MeshPart templates in ReplicatedStorage.ShellrazerGeneratedMeshes. The client waits for the complete bank and clones its MeshParts without allocating EditableMeshes. Shellrazer instantiates these meshes alongside invisible gameplay collision parts, weapon sockets and articulated drawbridges. The shell, neck and skull geometry is generated directly from Blender. The skull and neck share a motion transform so their junction stays connected while animated.

Use Rojo sync or build the place locally, then start a new play session. Both sizes appear in the fortress picker, both can serve as the hub, and the Juvenile uses the existing battlefield War Turtle slot. The Adult is between Juvenile and Dragon in the picker; no new Adult battlefield purchase or balance values are introduced.

Select a Shellrazer model in the client Explorer and check its ShellrazerMeshSource attribute. "Blender" indicates the generated MeshParts loaded. "Imported" indicates the manual bank below was used. "Parts" indicates fallback geometry; inspect Output for the error. Successful startup logs report 18 juvenile and 24 adult components both baked by the server and received by the client. Studio play-testing is required to confirm rendering and boarding. Published experiences must enable Allow Mesh / Image APIs under Experience Settings > Security and meet Roblox's eligibility requirements to use EditableMesh.

## Optional static mesh import

If using uploaded MeshParts instead, import the **current** Juvenile.glb and Adult.glb separately, preserving named nodes and the embedded palette. Put the models in ReplicatedStorage.ShellrazerMeshes, named Juvenile and Adult. Keep all object names (18 and 24 respectively), including lowercase body. The generated runtime meshes take priority when available. Part fallback is intentional for unsupported clients. Keep ShellrazerBounds in sync with the exports.

## Regeneration

Run blender -b --factory-startup --python-exit-code 1 -P tools/shellrazer.py from the repository root. This regenerates Blender files, exports, previews, palette, bounds, and packed client geometry. It overwrites generated files, so save manual Blender edits separately.
