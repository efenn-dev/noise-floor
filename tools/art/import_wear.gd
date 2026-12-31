@tool
extends EditorScenePostImport
## The 4.7 importer retains the paint array but can leave it disabled on
## surface zero. Enable it on painted surfaces before any in-game material
## copies are made. Keep eye, shadow, glass and other plain surfaces intact.

func _post_import(scene: Node) -> Object:
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null and mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
				mat.vertex_color_use_as_albedo = true
	return scene
