# gdstyle:ignore-file=quality/max-class-variables
class_name CityApplication
extends Control

# active city, document, and save state
var document_state := ActiveDocumentState.new()
# loaded assets
var asset_state := LoadedAssetState.new()
# active view settings
var view_state := ViewState.new()
# application preferences and asset dialogs
var preferences := AppPreferences.new()
var sc2x_conversion_dialog: ConfirmationDialog
var reference_import_dialog: Sc2AssetImportDialog
var reference_import_error_dialog: AcceptDialog
var graphics_source_error_dialog: AcceptDialog
var pack_update_dialog: ConfirmationDialog
# original text resources and newspaper session
var original_text_resources := OriginalTextResources.new()
var newspaper_state := NewspaperSessionState.new()
# tool state
var tool_state := ToolState.new()
# simulation session state
var simulation_state := SimulationSessionState.new()
# new city terrain session
var new_city_state := NewCityState.new()
# scurk placement session
var scurk_state := ScurkSessionState.new()
# timing measurements
var timing_state := TimingState.new()
# static and dynamic render caches and jobs
var render_caches := RenderCaches.new()
var static_render_state := StaticRenderState.new()
var palette_clock := PaletteAnimationClock.new()
# scene controls and pending ui workflows
var audio_controller: CityAudioController
var map_view: CityMapControl
var city_workspace: CityWorkspace
var city_menu_bar: CityMenuBar
var status_label: Label
var network_preview: NetworkPlacementPreview
var city_status_bar: CityStatusBar
var city_dialogs: CityDialogRegistry
var main_overlays: MainOverlayRegistry
var tile_set_dialog: FileDialog
var scurk_city_export_dialog: FileDialog
var scurk_print_pdf_dialog: FileDialog
var options_menu: MenuButton
var speed_menu: MenuButton
var view_menu: MenuButton
var view_menu_underground_items := false
var disasters_menu: MenuButton
var view_visibility_checks: Dictionary = {}
var view_layers_heading: Label
var city_toolbar: CityToolbar
var zoom_in_button: Button
var zoom_out_button: Button
var rotate_counter_clockwise_button: Button
var rotate_clockwise_button: Button
var main_menu: MainMenuControl
# hover and the mouse wheel go to the window under the cursor
var hover_focus: HoverFocusRouter
var scurk_editor: ScurkEditorControl
var desktop_presentation: CityDesktopPresentation
var scurk_place_print: ScurkPlacePrintControl
var scurk_print: ScurkPrintControl
var debug_overlay: CityDebugOverlay
# the engine output, also when the game does not start from a command line
var console_window: ConsoleWindow
# shared state for the controllers; rules and scene ownership stay elsewhere
var assets: ApplicationAssets = ApplicationAssets.new(self)
var interface: ApplicationInterface = ApplicationInterface.new(self)
var settings: ApplicationSettings = ApplicationSettings.new(self)
var scurk_workspace: ApplicationScurkWorkspace = ApplicationScurkWorkspace.new(self)
var scurk_output: ApplicationScurkOutput = ApplicationScurkOutput.new(self)
var camera_input: ApplicationCameraInput = ApplicationCameraInput.new(self)
var controls: ApplicationControls = ApplicationControls.new(self)
var menus: ApplicationMenus = ApplicationMenus.new(self)
var reports: ApplicationReports = ApplicationReports.new(self)
var new_city: ApplicationNewCity = ApplicationNewCity.new(self)
var city_files: ApplicationCityFiles = ApplicationCityFiles.new(self)
var city_session: ApplicationCitySession = ApplicationCitySession.new(self)
var budget: ApplicationBudget = ApplicationBudget.new(self)
var frame: ApplicationFrame = ApplicationFrame.new(self)
var static_render: ApplicationStaticRender = ApplicationStaticRender.new(self)
var city_png_export := ApplicationCityPngExport.new(document_state, view_state, asset_state,
	static_render.city_view_size, static_render.sprite_archive_for_view)
var map_render: ApplicationMapRender = ApplicationMapRender.new(self)
var moving_sprites: ApplicationMovingSprites = ApplicationMovingSprites.new(self)
var effects_audio := ApplicationEffectsAudio.new(document_state, view_state, asset_state,
	simulation_state, preferences, static_render.city_view_size, static_render.sprite_archive_for_view)
var current_tool: ApplicationCurrentTool = ApplicationCurrentTool.new(self)
var city_edits: ApplicationCityEdits = ApplicationCityEdits.new(self)
var network_edits: ApplicationNetworkEdits = ApplicationNetworkEdits.new(self)
var query_choices: ApplicationQueryChoices = ApplicationQueryChoices.new(self)
var route_edits: ApplicationRouteEdits = ApplicationRouteEdits.new(self)
var debug: ApplicationDebug = ApplicationDebug.new(self)
var debug_tools: ApplicationDebugTools = ApplicationDebugTools.new(self)
var updates := ApplicationUpdates.new(preferences)
var autosave: ApplicationAutosave = ApplicationAutosave.new(self)
# the JavaScript runtime of mods and developer scripts
var scripting: ApplicationScripting = ApplicationScripting.new(self)
# the local port where other programs, such as an LLM agent, play the game
var remote_api: ApplicationRemoteApi = ApplicationRemoteApi.new(self)
var _ios_scroll_accum := Vector2.ZERO


func _ready() -> void:
	# the window samples embedded dialogs with nearest filtering. keep the
	# earlier linear default for the application contents
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(preload("res://src/ui/shared/file_dialog_history.gd").new())
	add_child(WindowPixelFit.new())
	add_child(AppTooltips.new())
	hover_focus = HoverFocusRouter.new()
	add_child(hover_focus)
	hover_focus.attach(get_window())
	get_tree().auto_accept_quit = false

	if OS.has_feature("ios"):
		IosInput.attach()

	console_window = ConsoleWindow.new()
	console_window.toggle_shortcut = controls.is_console_shortcut
	add_child(console_window)
	scripting.attach_console(console_window.commands)
	scripting.apply_command_line(OS.get_cmdline_args() + OS.get_cmdline_user_args())
	remote_api.attach_console(console_window.commands)

	if asset_state.reference_root.is_empty():
		asset_state.reference_root = DataPack.default_folder()

	settings.load_app_settings()
	scripting.mods.load_all(ModCatalog.default_folder(), preferences.settings_path)
	get_window().size_changed.connect(_on_window_size_changed)
	assets.build_reference_import_dialogs()
	assets.initialize_runtime()
	updates.check_on_startup()
	# the port opens when the game can answer
	remote_api.apply_command_line(OS.get_cmdline_args() + OS.get_cmdline_user_args())

	if not AppPaths.error().is_empty():
		_show_data_folder_error()


func _show_data_folder_error() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Portable data folder"
	dialog.dialog_text = AppPaths.error()
	dialog.exclusive = true
	add_child(dialog)
	dialog.popup_centered.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		city_files.request_city_exit("quit")
	elif what == NOTIFICATION_WM_DPI_CHANGE:
		settings.apply_ui_scale()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		effects_audio.handle_application_focus_out()
		current_tool.hold_tool(ApplicationCurrentTool.NO_TOOL)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		effects_audio.handle_application_focus_in()


func _exit_tree() -> void:
	if new_city_state.preview_job != null and new_city_state.preview_job.thread.is_started():
		new_city_state.preview_job.thread.wait_to_finish()
	new_city_state.preview_job = null
	map_render.close_region_cache()
	debug_tools.close()

	if simulation_state.frame_simulation != null:
		simulation_state.frame_simulation.close()

	simulation_state.frame_simulation = null
	static_render.stop_render_job()
	city_png_export.close()
	autosave.close()
	remote_api.close()
	scripting.close()


func _process(delta: float) -> void:
	frame.process(delta)
	autosave.process(delta)
	scripting.process(delta)
	remote_api.process()

	if OS.has_feature("ios"):
		_ios_scroll_accum += IosInput.take_scroll()

		if absf(_ios_scroll_accum.y) >= 32.0:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP if _ios_scroll_accum.y < 0.0 else MOUSE_BUTTON_WHEEL_DOWN
			var pointer := IosInput.pointer_position()
			var window_size := DisplayServer.window_get_size()

			if window_size.x > 0:
				var scale_factor := get_viewport().get_visible_rect().size.x / float(window_size.x)
				pointer *= scale_factor * DisplayServer.screen_get_scale()

			wheel.position = pointer
			wheel.factor = 1.0
			Input.parse_input_event(wheel)
			_ios_scroll_accum.y = 0.0

		_ios_scroll_accum.x = 0.0


func _input(event: InputEvent) -> void:
	camera_input.input(event)


func _unhandled_key_input(event: InputEvent) -> void:
	camera_input.unhandled_key_input(event)


func _on_window_size_changed() -> void:
	settings.apply_ui_scale()
