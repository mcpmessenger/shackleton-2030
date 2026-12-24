extends Node3D
## One display unit: a single SubViewport on a glass quad.

const Page := preload("orion_page.gd")

var viewport: SubViewport
var screen: MeshInstance3D
var page_node: Control

func build(shared: Dictionary, seat_id: String, start_page: String, quad_size: Vector2, resolution: Vector2i) -> void:
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.size = resolution
	viewport.size_2d_override = Vector2i(640, 480) # pages are authored at 640x480
	viewport.size_2d_override_stretch = true
	viewport.disable_3d = true
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	page_node = Page.new()
	page_node.name = "Page"
	viewport.add_child(page_node)
	page_node.setup(shared, seat_id, start_page)
	screen = MeshInstance3D.new()
	screen.name = "Screen"
	var q := QuadMesh.new()
	q.size = quad_size
	screen.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = viewport.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen.material_override = mat
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(screen)

func redraw() -> void:
	page_node.refresh()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
