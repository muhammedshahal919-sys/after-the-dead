extends Node

signal completed(event_name: String, message: String, character_name: String)

const BACKEND_CONFIG_PATH := "res://account_backend.cfg"
const LOCAL_ACCOUNT_PATH := "user://account_registration.cfg"

var project_url := ""
var public_key := ""
var registered_email := ""
var user_id := ""
var access_token := ""
var _request_kind := ""
var _last_submitted_email := ""
var _http: HTTPRequest

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 20.0
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	_load_configuration()
	_load_local_account()

func is_configured() -> bool:
	return project_url.begins_with("https://") and not public_key.is_empty() and not public_key.contains("YOUR_")

func create_account(email: String, password: String) -> void:
	var clean_email := email.strip_edges().to_lower()
	if not is_configured():
		completed.emit("error", "Online accounts are not connected yet. Add your Supabase project URL and publishable key first.", "")
		return
	if registered_email != "":
		completed.emit("error", "This device already has a registered account. Sign in instead.", "")
		return
	if not _valid_email(clean_email):
		completed.emit("error", "Enter a valid email address.", "")
		return
	if password.length() < 8:
		completed.emit("error", "Use a password with at least 8 characters.", "")
		return
	_last_submitted_email = clean_email
	_request("/auth/v1/signup", {"email": clean_email, "password": password}, "signup")

func sign_in(email: String, password: String) -> void:
	var clean_email := email.strip_edges().to_lower()
	if not is_configured():
		completed.emit("error", "Online accounts are not connected yet. Add your Supabase project URL and publishable key first.", "")
		return
	if not _valid_email(clean_email) or password.is_empty():
		completed.emit("error", "Enter the email and password for your account.", "")
		return
	_last_submitted_email = clean_email
	_request("/auth/v1/token?grant_type=password", {"email": clean_email, "password": password}, "login")

func claim_character_name(requested_name: String) -> void:
	var clean_name := requested_name.strip_edges()
	if access_token.is_empty() or user_id.is_empty():
		completed.emit("error", "Sign in before choosing a character name.", "")
		return
	if not _valid_character_name(clean_name):
		completed.emit("error", "Use 3–16 letters, numbers, or underscores for the name.", "")
		return
	_request("/rest/v1/rpc/claim_character_name", {"requested_name": clean_name}, "claim_name", true)

func _load_configuration() -> void:
	var config := ConfigFile.new()
	if config.load(BACKEND_CONFIG_PATH) != OK:
		return
	project_url = str(config.get_value("supabase", "project_url", "")).strip_edges().trim_suffix("/")
	public_key = str(config.get_value("supabase", "publishable_key", "")).strip_edges()

func _load_local_account() -> void:
	var config := ConfigFile.new()
	if config.load(LOCAL_ACCOUNT_PATH) == OK:
		registered_email = str(config.get_value("account", "email", "")).strip_edges().to_lower()

func _save_local_account(email: String) -> void:
	registered_email = email
	var config := ConfigFile.new()
	config.set_value("account", "email", registered_email)
	var result := config.save(LOCAL_ACCOUNT_PATH)
	if result != OK:
		push_warning("Could not remember the account email on this device.")

func _request(endpoint: String, payload: Dictionary, kind: String, authenticated := false) -> void:
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		completed.emit("error", "Another account request is still running. Please wait.", "")
		return
	var headers := PackedStringArray(["apikey: " + public_key, "Content-Type: application/json", "Accept: application/json"])
	if authenticated and not access_token.is_empty():
		headers.append("Authorization: Bearer " + access_token)
	_request_kind = kind
	var url := project_url + endpoint
	var method := HTTPClient.METHOD_GET if kind == "profile" else HTTPClient.METHOD_POST
	var body := "" if method == HTTPClient.METHOD_GET else JSON.stringify(payload)
	var result := _http.request(url, headers, method, body)
	if result != OK:
		_request_kind = ""
		completed.emit("error", "Could not start the online account request. Check your connection.", "")

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var finished_kind := _request_kind
	_request_kind = ""
	var response_text := body.get_string_from_utf8()
	var data: Variant = JSON.parse_string(response_text)
	if result != HTTPRequest.RESULT_SUCCESS:
		completed.emit("error", "The account service could not be reached. Check your internet connection.", "")
		return
	if response_code < 200 or response_code >= 300:
		completed.emit("error", _format_service_error(data, response_code), "")
		return
	if not data is Dictionary and finished_kind != "profile":
		completed.emit("error", "The account service returned an unexpected response.", "")
		return

	match finished_kind:
		"signup":
			var email := str(data.get("email", "")).strip_edges().to_lower()
			var user_data: Variant = data.get("user", null)
			if email.is_empty() and user_data is Dictionary:
				email = str(user_data.get("email", "")).strip_edges().to_lower()
			if email.is_empty():
				email = _last_submitted_email
			_save_local_account(email)
			_store_session(data)
			if access_token.is_empty():
				completed.emit("email_confirmation", "Account created. Verify your email, then sign in to choose your character name.", "")
			else:
				completed.emit("name_required", "Account created. Now choose your unique character name.", "")
		"login":
			_store_session(data)
			if access_token.is_empty() or user_id.is_empty():
				completed.emit("error", "The account service did not return a valid sign-in session.", "")
				return
			_save_local_account(_last_submitted_email)
			_request("/rest/v1/profiles?select=character_name&id=eq." + user_id + "&limit=1", {}, "profile", true)
		"profile":
			if data is Array and not data.is_empty():
				var profile: Dictionary = data[0]
				completed.emit("signed_in", "Welcome back.", str(profile.get("character_name", "")))
			else:
				completed.emit("name_required", "Sign-in complete. Choose your unique character name.", "")
		"claim_name":
			completed.emit("name_claimed", "Character name reserved for this account.", str(data).trim_prefix("\"").trim_suffix("\""))
		_:
			completed.emit("error", "Unknown account response.", "")

func _store_session(data: Dictionary) -> void:
	var session: Dictionary = data
	var session_data: Variant = data.get("session", null)
	if session_data is Dictionary:
		session = session_data
	access_token = str(session.get("access_token", data.get("access_token", "")))
	var user: Variant = data.get("user", session.get("user", {}))
	if user is Dictionary:
		user_id = str(user.get("id", ""))
	else:
		user_id = ""

func _format_service_error(data: Variant, response_code: int) -> String:
	if data is Dictionary:
		var service_message := str(data.get("msg", data.get("message", data.get("error_description", ""))))
		if service_message.to_lower().contains("duplicate key") or service_message.to_lower().contains("unique") or str(data.get("code", "")) == "23505":
			return "That character name is already taken. Choose another."
		if not service_message.is_empty():
			if service_message.to_lower().contains("invalid login credentials"):
				return "Email or password is incorrect."
			return service_message
	return "Account request failed (HTTP %d). Check the service settings." % response_code

func _valid_email(value: String) -> bool:
	var expression := RegEx.new()
	expression.compile("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")
	return expression.search(value) != null

func _valid_character_name(value: String) -> bool:
	var expression := RegEx.new()
	expression.compile("^[A-Za-z0-9_]{3,16}$")
	return expression.search(value) != null
