extends SceneTree

# Use Godot itself to encode the active project settings for Android.
func _initialize():
    var args := OS.get_cmdline_user_args()
    if args.size() != 1 or not args[0].ends_with("/project.binary"):
        quit(2)
        return
    var status := ProjectSettings.save_custom(args[0])
    if status != OK:
        push_error(error_string(status))
    quit(0 if status == OK else 1)
