# In-game ImGui overlay

The payload now has an in-process GLES overlay path in app/src/main/jni/in_game_overlay.cpp.

## Frame integration

- The payload resolves and hooks eglSwapBuffers with Dobby after it is loaded in the Minecraft process.
- On the thread that owns Minecraft's current EGL context, it creates a Dear ImGui context and initializes the existing OpenGL3 backend with the GLES 3 shader dialect.
- It renders the existing BeginDraw() menu and notifications immediately before forwarding the original eglSwapBuffers call.
- It does not call glClear, create a second Android window, or replace libminecraftpe.so.
- The renderer checks the current EGL context and surface dimensions and reinitializes its ImGui context if the EGL context changes.

## Input integration

The APK injector adds a MainActivity.dispatchTouchEvent override that forwards touch coordinates and masked action codes to Bootstrap.onTouch. The native bridge updates ImGui's mouse state and consumes the gesture only when ImGui requested mouse capture at the initial down event. Other touch gestures continue to the game's superclass dispatch.

The injector intentionally refuses to add a duplicate override if MainActivity already defines dispatchTouchEvent; that APK needs a targeted merge into its existing method.

## Current limitations

- This implementation targets Minecraft's EGL/OpenGL ES rendering path because Apollon's bundled renderer is imgui_impl_opengl3. It does not implement Vulkan rendering. If a target build uses Vulkan without an EGL swap path, the menu will not render and a Vulkan backend/frame integration will be required.
- No Minecraft 26.70 APK or libminecraftpe.so has been supplied, so the actual Activity hierarchy, EGL path, frame behavior, and touch routing have not been runtime-verified against 26.70.
- The 26.70 native gameplay offsets remain disabled until validated against the exact ARM64 game library.
- A successful native compile only verifies the payload build; it does not prove the overlay works in-game. Device testing is still required.
