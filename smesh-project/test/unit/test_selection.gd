extends GutTest

const SmeshSelection = preload("res://addons/smesh/editor/selection.gd")

func test_defaults_to_object_mode_empty():
    var s := SmeshSelection.new()
    assert_eq(s.mode, SmeshSelection.OBJECT)
    assert_eq(s.faces.size(), 0)
    assert_eq(s.edges.size(), 0)
    assert_eq(s.verts.size(), 0)

func test_replace_face_selection():
    var s := SmeshSelection.new()
    s.mode = SmeshSelection.FACE
    s.apply_pick(3, false, false)   # plain click -> replace
    assert_eq(Array(s.faces), [3])
    s.apply_pick(5, false, false)
    assert_eq(Array(s.faces), [5], "plain click replaces")

func test_additive_face_selection():
    var s := SmeshSelection.new()
    s.mode = SmeshSelection.FACE
    s.apply_pick(3, true, false)    # shift -> add
    s.apply_pick(5, true, false)
    assert_eq(Array(s.faces), [3, 5])
    s.apply_pick(3, true, false)    # shift on already-selected -> no duplicate
    assert_eq(Array(s.faces), [3, 5])

func test_toggle_face_selection():
    var s := SmeshSelection.new()
    s.mode = SmeshSelection.FACE
    s.apply_pick(3, false, true)    # ctrl -> toggle on
    s.apply_pick(5, false, true)
    s.apply_pick(3, false, true)    # ctrl -> toggle off
    assert_eq(Array(s.faces), [5])

func test_switching_mode_clears_selection():
    var s := SmeshSelection.new()
    s.mode = SmeshSelection.FACE
    s.apply_pick(2, false, false)
    s.set_mode(SmeshSelection.VERTEX)
    assert_eq(s.faces.size(), 0, "changing mode clears prior selection")
    assert_eq(s.mode, SmeshSelection.VERTEX)

func test_apply_pick_routes_by_mode():
    var s := SmeshSelection.new()
    s.set_mode(SmeshSelection.EDGE)
    s.apply_pick(7, false, false)
    assert_eq(Array(s.edges), [7])
    assert_eq(s.faces.size(), 0)

func test_pick_negative_one_clears_on_plain_click():
    var s := SmeshSelection.new()
    s.set_mode(SmeshSelection.FACE)
    s.apply_pick(4, false, false)
    s.apply_pick(-1, false, false)  # clicked empty space, plain -> clear
    assert_eq(s.faces.size(), 0)
