## Browser-native file download, file upload, and IndexedDB sync bridge for Web
## HTML5 exports. Safe no-op / false fallback on desktop & headless platforms.
class_name SmaWebIo
extends RefCounted

static var _upload_cb: Variant = null
static var _pending_handler: Callable = Callable()


static func is_web() -> bool:
	return OS.has_feature("web")


static func viewport_css_size(fallback: Vector2i) -> Vector2i:
	if not is_web():
		return fallback
	var browser := JavaScriptBridge.get_interface("window")
	if browser == null:
		return fallback
	var width := int(browser.innerWidth)
	var height := int(browser.innerHeight)
	return Vector2i(width, height) if width > 1 and height > 1 else fallback


static func flush_idb() -> void:
	if not is_web():
		return
	JavaScriptBridge.eval(
		"if (typeof FS !== 'undefined' && FS.syncfs) { FS.syncfs(false, function(_err){}); }",
		true
	)


static func download_bytes(bytes: PackedByteArray, filename: String, mime: String) -> bool:
	if not is_web() or bytes.is_empty():
		return false
	JavaScriptBridge.download_buffer(bytes, filename, mime)
	return true


static func download_json(payload: Dictionary, filename: String) -> bool:
	if not is_web() or payload.is_empty():
		return false
	var encoded := JSON.stringify(payload, "  ").to_utf8_buffer()
	return download_bytes(encoded, filename, "application/json")


static func prompt_json_upload(handler: Callable) -> bool:
	if not is_web() or not handler.is_valid():
		return false
	_pending_handler = handler
	if _upload_cb == null:
		_upload_cb = JavaScriptBridge.create_callback(_on_js_file_loaded)
	var win := JavaScriptBridge.get_interface("window")
	if win == null:
		return false
	win._smaOnJsonUpload = _upload_cb
	JavaScriptBridge.eval("""
		(function() {
			var inp = document.createElement('input');
			inp.type = 'file';
			inp.accept = '.json,application/json';
			inp.style.display = 'none';
			inp.onchange = function(ev) {
				var file = ev.target.files && ev.target.files[0];
				if (!file) { inp.remove(); return; }
				var reader = new FileReader();
				reader.onload = function() {
					if (window._smaOnJsonUpload) {
						window._smaOnJsonUpload(String(reader.result || ''));
					}
					inp.remove();
				};
				reader.readAsText(file);
			};
			document.body.appendChild(inp);
			inp.click();
		})();
	""", true)
	return true


static func _on_js_file_loaded(args: Array) -> void:
	if args.is_empty() or not _pending_handler.is_valid():
		return
	var text := String(args[0])
	var cb := _pending_handler
	_pending_handler = Callable()
	cb.call(text)


static func query_param(name: String) -> String:
	if not is_web():
		return ""
	var browser := JavaScriptBridge.get_interface("window")
	return query_value(String(browser.location.search), name) if browser != null else ""


static func query_value(search: String, name: String) -> String:
	if name.is_empty():
		return ""
	for item in search.trim_prefix("?").split("&", false):
		var pair := item.split("=", true, 1)
		if pair.size() == 2 and pair[0].replace("+", " ").uri_decode() == name:
			return pair[1].replace("+", " ").uri_decode()
	return ""


static func share_url_for(base: String, param_name: String, value: String) -> String:
	if base.is_empty() or param_name.is_empty() or value.is_empty():
		return ""
	return base.get_slice("#", 0).get_slice("?", 0) + "?" + param_name.uri_encode() + "=" + value.uri_encode()


static func copy_share_url(param_name: String, value: String) -> bool:
	if value.is_empty():
		return false
	if not is_web():
		if DisplayServer.get_name() == "headless":
			return false
		DisplayServer.clipboard_set(value)
		return true
	var browser := JavaScriptBridge.get_interface("window")
	if browser == null:
		return false
	var base := String(browser.location.origin) + String(browser.location.pathname)
	var text := share_url_for(base, param_name, value) if not param_name.is_empty() else value
	# Keep the synchronous copy inside the invoking button gesture and restore focus.
	var result: Variant = JavaScriptBridge.eval("""
		(function(text) {
			const active = document.activeElement;
			const field = document.createElement("textarea");
			field.value = text;
			field.readOnly = true;
			field.style.cssText = "position:fixed;left:0;top:0;opacity:0;pointer-events:none";
			document.body.appendChild(field);
			field.select();
			field.setSelectionRange(0, field.value.length);
			try { return document.execCommand("copy"); }
			catch (_) { return false; }
			finally {
				field.remove();
				if (active) active.focus({preventScroll:true});
			}
		})(%s)
	""" % JSON.stringify(text), true)
	return bool(result)
