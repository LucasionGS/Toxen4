# media_kit_video (patched)

A copy of [media_kit_video 2.0.1](https://pub.dev/packages/media_kit_video/versions/2.0.1) (MIT, see `LICENSE`) with one change in `linux/video_output.cc`; the example app is left out.

Flutter 3.50's Linux embedder renders with Impeller on its own raster thread, so no EGL context is current on the platform thread where `video_output_new` runs. The plugin then printed `EGL display or context is invalid` and fell back to software rendering: every video frame was scaled on the CPU and copied to the GPU, and videos made the whole app stutter.

The patch gets the EGL display the way Flutter's `FlOpenGLManager` does (`eglGetPlatformDisplayEXT` on GDK's Wayland or X11 display, which returns Flutter's own `EGLDisplay`) and picks a config with the same attributes. The rest of the GPU path is unchanged: mpv renders in an isolated context and the texture shares the frame with Flutter's context through an EGLImage. On dispose, the plugin's context is released when Flutter's wasn't current.

Drop this override once an upstream release handles a raster-thread embedder.
