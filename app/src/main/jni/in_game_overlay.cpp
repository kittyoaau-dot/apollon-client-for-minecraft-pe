// In-process Dear ImGui renderer for Minecraft's EGL/GLES frame.
// This draws immediately before the game's eglSwapBuffers; it never clears or
// replaces the Minecraft framebuffer and does not touch libminecraftpe.so.
#include <jni.h>
#include <android/log.h>
#include <dlfcn.h>
#include <pthread.h>
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <mutex>

#include "ImGui/imgui.h"
#include "ImGui/backends/imgui_impl_opengl3.h"
#include "Includes/Dobby/dobby.h"

#define APOLLON_LOG(...) __android_log_print(ANDROID_LOG_INFO, "ApollonOverlay", __VA_ARGS__)

extern void BeginDraw();
extern void RenderNotifications();
extern bool panic;

namespace {
using EglSwapBuffers = EGLBoolean (*)(EGLDisplay, EGLSurface);
EglSwapBuffers g_originalSwapBuffers = nullptr;
EGLContext g_imguiContext = EGL_NO_CONTEXT;
bool g_imguiReady = false;
bool g_menuVisible = true;
bool g_touchCaptured = false;
std::mutex g_imguiMutex;

void ShutdownContext() {
    if (!g_imguiReady) return;
    ImGui_ImplOpenGL3_Shutdown();
    ImGui::DestroyContext();
    g_imguiReady = false;
    g_imguiContext = EGL_NO_CONTEXT;
}

bool EnsureContext(EGLDisplay display, EGLSurface surface) {
    const EGLContext current = eglGetCurrentContext();
    if (current == EGL_NO_CONTEXT) return false;
    if (g_imguiReady && current != g_imguiContext) ShutdownContext();
    if (!g_imguiReady) {
        IMGUI_CHECKVERSION();
        ImGui::CreateContext();
        ImGuiIO& io = ImGui::GetIO();
        io.IniFilename = nullptr;
        io.ConfigWindowsMoveFromTitleBarOnly = true;
        ImGui::StyleColorsDark();
        if (!ImGui_ImplOpenGL3_Init("#version 300 es")) {
            ImGui::DestroyContext();
            return false;
        }
        g_imguiContext = current;
        g_imguiReady = true;
        APOLLON_LOG("In-game ImGui renderer initialized on EGL context %p", current);
    }

    EGLint width = 0, height = 0;
    if (!eglQuerySurface(display, surface, EGL_WIDTH, &width) ||
        !eglQuerySurface(display, surface, EGL_HEIGHT, &height) ||
        width <= 0 || height <= 0) return false;
    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2((float)width, (float)height);
    io.DisplayFramebufferScale = ImVec2(1.0f, 1.0f);
    return true;
}

EGLBoolean HookedEglSwapBuffers(EGLDisplay display, EGLSurface surface) {
    if (g_originalSwapBuffers) {
        std::lock_guard<std::mutex> lock(g_imguiMutex);
        if (EnsureContext(display, surface) && g_menuVisible && !panic) {
            ImGui_ImplOpenGL3_NewFrame();
            ImGui::NewFrame();
            BeginDraw();
            RenderNotifications();
            ImGui::Render();
            // No glClear: Minecraft's already-rendered frame remains intact.
            ImGui_ImplOpenGL3_RenderDrawData(ImGui::GetDrawData());
        }
        return g_originalSwapBuffers(display, surface);
    }
    return EGL_FALSE;
}

__attribute__((constructor)) void InstallEglOverlayHook() {
    void* target = DobbySymbolResolver("libEGL.so", "eglSwapBuffers");
    if (!target) {
        void* handle = dlopen("libEGL.so", RTLD_NOW);
        if (handle) target = dlsym(handle, "eglSwapBuffers");
    }
    if (!target) {
        APOLLON_LOG("Could not resolve eglSwapBuffers; in-game renderer not installed");
        return;
    }
    const int result = DobbyHook(target, (void*)HookedEglSwapBuffers,
                                 (void**)&g_originalSwapBuffers);
    if (result != 0 || !g_originalSwapBuffers) {
        APOLLON_LOG("eglSwapBuffers hook failed: %d", result);
        g_originalSwapBuffers = nullptr;
        return;
    }
    APOLLON_LOG("Installed in-process eglSwapBuffers renderer hook");
}
} // namespace

extern "C" JNIEXPORT jboolean JNICALL
Java_com_apollon_Bootstrap_onTouch(JNIEnv*, jclass, jfloat x, jfloat y, jint action) {
    std::lock_guard<std::mutex> lock(g_imguiMutex);
    if (!g_imguiReady || !g_menuVisible) return JNI_FALSE;
    ImGuiIO& io = ImGui::GetIO();
    io.MousePos = ImVec2(x, y);
    if (action == 0) { // ACTION_DOWN: decide capture once for the entire gesture.
        g_touchCaptured = io.WantCaptureMouse;
        io.MouseDown[0] = true;
        return g_touchCaptured ? JNI_TRUE : JNI_FALSE;
    }
    if (action == 2) { // ACTION_MOVE
        return g_touchCaptured ? JNI_TRUE : JNI_FALSE;
    }
    if (action == 1 || action == 3) { // ACTION_UP / ACTION_CANCEL
        const bool captured = g_touchCaptured;
        io.MouseDown[0] = false;
        g_touchCaptured = false;
        return captured ? JNI_TRUE : JNI_FALSE;
    }
    return g_touchCaptured ? JNI_TRUE : JNI_FALSE;
}
