extends GutTest

const SmeshUV = preload("res://addons/smesh/runtime/mesh/uv.gd")

func test_x_facing_uses_zy_plane():
    # +X face: project onto the Z (u) / Y (v) plane.
    var uv := SmeshUV.planar_uv(Vector3(1, 0.5, 0.25), Vector3(1, 0, 0), 1.0)
    assert_almost_eq(uv, Vector2(0.25, 0.5), Vector2(0.001, 0.001))

func test_y_facing_uses_xz_plane():
    var uv := SmeshUV.planar_uv(Vector3(0.3, 1, 0.4), Vector3(0, 1, 0), 1.0)
    assert_almost_eq(uv, Vector2(0.3, 0.4), Vector2(0.001, 0.001))

func test_z_facing_uses_xy_plane():
    var uv := SmeshUV.planar_uv(Vector3(0.3, 0.6, 1), Vector3(0, 0, 1), 1.0)
    assert_almost_eq(uv, Vector2(0.3, 0.6), Vector2(0.001, 0.001))

func test_scale_multiplies_uv():
    var uv := SmeshUV.planar_uv(Vector3(0, 2, 0), Vector3(0, 0, 1), 0.5)
    assert_almost_eq(uv, Vector2(0, 1), Vector2(0.001, 0.001))

func test_negative_normal_uses_same_plane():
    # -X face projects onto the same Z/Y plane as +X (dominant axis is |x|).
    var uv := SmeshUV.planar_uv(Vector3(-1, 0.5, 0.25), Vector3(-1, 0, 0), 1.0)
    assert_almost_eq(uv, Vector2(0.25, 0.5), Vector2(0.001, 0.001))

func test_transform_identity_returns_base():
    var uv := SmeshUV.transform_uv(Vector2(2, 3), Vector2.ONE, 0.0, Vector2.ZERO)
    assert_almost_eq(uv, Vector2(2, 3), Vector2(0.001, 0.001))

func test_transform_scale_multiplies():
    var uv := SmeshUV.transform_uv(Vector2(2, 4), Vector2(0.5, 0.25), 0.0, Vector2.ZERO)
    assert_almost_eq(uv, Vector2(1, 1), Vector2(0.001, 0.001))

func test_transform_offset_added_last():
    var uv := SmeshUV.transform_uv(Vector2(1, 1), Vector2.ONE, 0.0, Vector2(10, 20))
    assert_almost_eq(uv, Vector2(11, 21), Vector2(0.001, 0.001))

func test_transform_rotation_90():
    var uv := SmeshUV.transform_uv(Vector2(1, 0), Vector2.ONE, deg_to_rad(90.0), Vector2.ZERO)
    assert_almost_eq(uv, Vector2(0, 1), Vector2(0.001, 0.001))
