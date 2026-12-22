/* Small standalone Win64 GUI utility for the dedicated MoP Wine desktop.
 * Declare just the Win32 ABI we use so Apple's clang needs no Windows SDK. */
typedef void *Handle;
typedef struct { int left, top, right, bottom; } Rect;
typedef struct { unsigned size; Rect monitor, work; unsigned flags; } Monitor;
__declspec(dllimport) Handle FindWindowA(const char *, const char *);
__declspec(dllimport) int IsWindowVisible(Handle);
__declspec(dllimport) int IsIconic(Handle);
__declspec(dllimport) int GetWindowLongA(Handle, int);
__declspec(dllimport) int SetWindowLongA(Handle, int, int);
__declspec(dllimport) int GetClientRect(Handle, Rect *);
__declspec(dllimport) int GetWindowRect(Handle, Rect *);
__declspec(dllimport) Handle MonitorFromWindow(Handle, unsigned);
__declspec(dllimport) int GetMonitorInfoA(Handle, Monitor *);
__declspec(dllimport) int SetWindowPos(Handle, Handle, int, int, int, int, unsigned);
__declspec(dllimport) void Sleep(unsigned);
__declspec(dllimport) unsigned GetEnvironmentVariableA(const char *, char *, unsigned);

enum { GWL_STYLE = -16, WS_THICKFRAME = 0x40000, WS_MAXIMIZE = 0x1000000,
       WS_OVERLAPPEDWINDOW = 0xcf0000, WS_POPUP = 0x80000000u,
       MONITOR_DEFAULTTONEAREST = 2, SWP_NOZORDER = 4, SWP_NOACTIVATE = 16,
       SWP_FRAMECHANGED = 32 };

int mainCRTStartup(void) {
    /* Rebuffed can show a small startup window before WoW creates its own. */
    Rect win, client;
    Handle game = 0;
    for (int attempt = 0; attempt < 120; ++attempt) {
        game = FindWindowA(0, "World of Warcraft");
        if (game && IsWindowVisible(game) && GetClientRect(game, &client) &&
            client.right >= 800 && client.bottom >= 600) break;
        game = 0;
        Sleep(500);
    }
    if (!game) return 1;
    Sleep(1000);
    int style = GetWindowLongA(game, GWL_STYLE);
    if (IsIconic(game) || (style & WS_MAXIMIZE)) return 3;
    Monitor m = {sizeof m};
    if (!GetClientRect(game, &client) || !GetWindowRect(game, &win) ||
        !GetMonitorInfoA(MonitorFromWindow(game, MONITOR_DEFAULTTONEAREST), &m)) return 4;
    char option[2];
    if (!GetEnvironmentVariableA("MOP_MOVABLE", option, sizeof option)) {
        Rect r = m.monitor;
        int width = r.right - r.left, height = r.bottom - r.top;
        if (!(style & WS_THICKFRAME) && client.right == width && client.bottom == height)
            return 0;
        if (!(style & WS_THICKFRAME)) return 3;
        if (!SetWindowLongA(game, GWL_STYLE, (style & ~WS_OVERLAPPEDWINDOW) | WS_POPUP))
            return 8;
        unsigned flags = SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED;
        if (SetWindowPos(game, 0, r.left, r.top, width, height, flags) &&
            GetClientRect(game, &client) && client.right == width && client.bottom == height)
            return 0;
        SetWindowLongA(game, GWL_STYLE, style);
        SetWindowPos(game, 0, win.left, win.top, win.right-win.left, win.bottom-win.top, flags);
        return 9;
    }
    if (!(style & WS_THICKFRAME)) return 3;
    /* Include Wine's decoration sizes, and leave smaller laptop displays alone. */
    int width = option[0] == '3' ? 1280 : option[0] == '2' ? 1600 : 1920;
    int height = width * 9 / 16;
    int w = width + win.right - win.left - client.right;
    int h = height + win.bottom - win.top - client.bottom;
    int dx = m.work.right - m.work.left - w, dy = m.work.bottom - m.work.top - h;
    if (dx < 0 || dy < 0) return 5;
    if (!SetWindowPos(game, 0, m.work.left + dx/2, m.work.top + dy/2, w, h,
                      SWP_NOZORDER | SWP_NOACTIVATE)) return 6;
    if (!GetClientRect(game, &client) || client.right != width || client.bottom != height) return 7;
    return 0;
}
