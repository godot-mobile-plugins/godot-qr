#
# Copyright (c) 2026-present Godot Mobile Plugins (https://github.com/godot-mobile-plugins)
#

# Checks how the QR node behaves when the mobile (Android/iOS) part of the plugin is missing, as
# on a desktop build: it must report the missing singleton and fail safely. The tests run on a
# Godot editor build, like a project run from the editor, so the missing singleton is reported as
# a warning; exported builds report it as an error.
#
# The model tests check that the GDScript classes read and write the dictionary keys used by the
# Android and iOS plugins. The last tests replace the native singleton with FakeSingleton to check
# that the node forwards method calls to it and re-emits its signals.
extends IntegrationTest

const SINGLETON_NAME: String = "QRPlugin"
const NOT_INITIALIZED: String = "QRPlugin plugin not initialized"


# Stands in for the native singleton: declares the native signals and records method calls
class FakeSingleton:
	extends Object

	signal qr_detected(data: String)
	signal qr_scan_failed(error: Dictionary)

	var calls: Array = []
	var generate_result: Dictionary = {}

	func generate_qr(a_uri: String, a_size: int, a_foreground: int, a_background: int) -> Dictionary:
		calls.append(["generate_qr", a_uri, a_size, a_foreground, a_background])
		return generate_result

	func scan_qr(a_image: Dictionary) -> void:
		calls.append(["scan_qr", a_image])


var _node: QR
var _fake: FakeSingleton


func before_each() -> void:
	_node = QR.new()


func after_each() -> void:
	if is_instance_valid(_node):
		_node.free()
	_node = null
	if is_instance_valid(_fake):
		_fake.free()
	_fake = null


func test_native_singleton_is_not_available() -> void:
	assert_false(Engine.has_singleton(SINGLETON_NAME), "no native plugin is expected in headless desktop Godot")


func test_ready_warns_about_missing_singleton() -> void:
	await _add_node()


func test_methods_fail_safely_without_native_plugin() -> void:
	await _add_node()
	assert_true(
		_node.generate_qr_image("https://godotengine.org") == null, "no image is expected without the native plugin"
	)
	_node.scan_qr_image(Image.create_empty(2, 2, false, Image.FORMAT_RGBA8))
	expect_error(NOT_INITIALIZED, 2)


func test_application_resumed_retries_singleton_lookup() -> void:
	await _add_node()
	_node.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	expect_warning("%s singleton not found on this platform!" % SINGLETON_NAME)


func test_signals_are_declared() -> void:
	var __detected_args: Array = _signal_args("qr_detected")
	assert_eq(__detected_args.size(), 1, "qr_detected must have one argument")
	if __detected_args.size() == 1:
		assert_eq(__detected_args[0].type, TYPE_STRING, "qr_detected argument must be a String")
	var __failed_args: Array = _signal_args("qr_scan_failed")
	assert_eq(__failed_args.size(), 1, "qr_scan_failed must have one argument")
	if __failed_args.size() == 1:
		assert_eq(__failed_args[0].type, TYPE_OBJECT, "qr_scan_failed argument must be an object")


func test_image_info_round_trips_an_image() -> void:
	var __image: Image = Image.create_empty(3, 2, false, Image.FORMAT_RGBA8)
	__image.set_pixel(1, 1, Color(1, 0, 0, 1))
	var __info: ImageInfo = ImageInfo.create_from_image(__image)
	var __data: Dictionary = __info.get_raw_data()
	var __keys: Array = __data.keys().map(func(a_key: Variant) -> String: return str(a_key))
	assert_eq(__keys, ["buffer", "width", "height", "format", "has_mipmaps"], "native keys")
	assert_eq(__info.get_width(), 3)
	assert_eq(__info.get_height(), 2)
	assert_eq(__info.get_format(), Image.FORMAT_RGBA8)
	assert_false(__info.has_mipmaps(), "the image has no mipmaps")
	assert_true(__info.is_valid(), "an ImageInfo built from an image must be valid")
	var __copy: Image = __info.to_image()
	assert_not_null(__copy, "to_image() must return an image")
	if __copy:
		assert_eq(__copy.get_size(), Vector2i(3, 2))
		assert_eq(__copy.get_pixel(1, 1), Color(1, 0, 0, 1))


func test_image_info_defaults_for_missing_keys() -> void:
	var __info: ImageInfo = ImageInfo.new({})
	assert_true(__info.get_buffer().is_empty(), "the buffer must default to empty")
	assert_eq(__info.get_width(), 0)
	assert_eq(__info.get_height(), 0)
	assert_eq(__info.get_format(), Image.FORMAT_RGBA8, "the format must default to RGBA8")
	assert_false(__info.is_valid(), "an ImageInfo without data must be invalid")


func test_scan_error_reads_native_keys() -> void:
	var __error: ScanError = ScanError.new({"code": 2, "description": "No QR code found"})
	assert_eq(__error.get_code(), ScanError.Code.NO_CODE_DETECTED)
	assert_eq(__error.get_description(), "No QR code found")


func test_scan_error_codes_match_native_values() -> void:
	# Same order as ScanError.Code on Android and Code in ScanResult.swift on iOS
	assert_eq(ScanError.Code.NONE, 0)
	assert_eq(ScanError.Code.INVALID_IMAGE, 1)
	assert_eq(ScanError.Code.NO_CODE_DETECTED, 2)
	assert_eq(ScanError.Code.SCANNER_FAILURE, 3)
	assert_eq(ScanError.Code.INTERNAL_ERROR, 4)


func test_generate_qr_image_forwards_to_native_singleton() -> void:
	_use_fake_singleton()
	var __pixels: PackedByteArray = PackedByteArray([0, 0, 0, 255, 255, 255, 255, 255])
	_fake.generate_result = {"buffer": __pixels, "width": 2, "height": 1}
	var __image: Image = _node.generate_qr_image("https://godotengine.org", 64, Color.RED, Color.BLUE)
	assert_eq(
		_fake.calls,
		[["generate_qr", "https://godotengine.org", 64, Color.RED.to_argb32(), Color.BLUE.to_argb32()]],
		"colors must be passed as ARGB integers"
	)
	assert_not_null(__image, "the native result must be turned into an image")
	if __image:
		assert_eq(__image.get_size(), Vector2i(2, 1))
		assert_eq(__image.get_pixel(0, 0), Color(0, 0, 0, 1))
		assert_eq(__image.get_pixel(1, 0), Color(1, 1, 1, 1))


func test_generate_qr_image_reports_invalid_native_result() -> void:
	_use_fake_singleton()
	assert_true(_node.generate_qr_image("https://godotengine.org") == null, "no image is expected for invalid data")
	expect_error("%s: Failed to generate QR image" % SINGLETON_NAME)


func test_generate_qr_texture_wraps_the_image() -> void:
	_use_fake_singleton()
	_fake.generate_result = {"buffer": PackedByteArray([0, 0, 0, 255]), "width": 1, "height": 1}
	var __texture: ImageTexture = _node.generate_qr_texture("https://godotengine.org")
	assert_not_null(__texture, "generate_qr_texture() must return a texture")
	if __texture:
		assert_eq(__texture.get_size(), Vector2(1, 1))


func test_scan_qr_image_sends_rgba_image_data() -> void:
	_use_fake_singleton()
	var __image: Image = Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
	_node.scan_qr_image(__image)
	assert_eq(_fake.calls.size(), 1, "scan_qr must be called once")
	if _fake.calls.size() == 1:
		assert_eq(_fake.calls[0][0], "scan_qr")
		var __data: Dictionary = _fake.calls[0][1]
		assert_eq(__data["width"], 2)
		assert_eq(__data["height"], 2)
		assert_eq(__data["format"], Image.FORMAT_RGBA8, "images must be converted to RGBA8")
		assert_eq(__data["buffer"].size(), 2 * 2 * 4)
	assert_eq(__image.get_format(), Image.FORMAT_RGB8, "the caller's image must not be converted")


func test_native_signals_are_re_emitted() -> void:
	_use_fake_singleton()
	var __received: Array = []
	_node.qr_detected.connect(func(a_data: String) -> void: __received.append(["qr_detected", a_data]))
	_node.qr_scan_failed.connect(func(a_error: ScanError) -> void: __received.append(["qr_scan_failed", a_error]))
	_fake.qr_detected.emit("https://godotengine.org")
	_fake.qr_scan_failed.emit({"code": 1, "description": "Invalid image"})
	assert_eq(__received.size(), 2, "both native signals must be re-emitted")
	if __received.size() == 2:
		assert_eq(__received[0], ["qr_detected", "https://godotengine.org"])
		assert_eq(__received[1][0], "qr_scan_failed")
		var __error: Variant = __received[1][1]
		assert_true(__error is ScanError, "qr_scan_failed must pass a ScanError")
		if __error is ScanError:
			assert_eq(__error.get_code(), ScanError.Code.INVALID_IMAGE)
			assert_eq(__error.get_description(), "Invalid image")


func _add_node() -> void:
	tree.root.add_child(_node)
	await wait_frames()
	expect_warning("%s singleton not found on this platform!" % SINGLETON_NAME)


func _use_fake_singleton() -> void:
	_fake = FakeSingleton.new()
	_node._plugin_singleton = _fake
	_node._connect_signals()


func _signal_args(a_name: String) -> Array:
	for __signal in _node.get_signal_list():
		if __signal.name == a_name:
			return __signal.args
	return []
