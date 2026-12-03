# Login shells only.  Some Linux distros' /etc/zprofile sources /etc/profile, which resets PATH after
# .zshenv built it.  On macOS .zshenv skips the global files, so this changes nothing there.
path-rebuild
