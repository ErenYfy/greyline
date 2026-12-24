"""Starts a program on a Windows desktop of its own, which nobody sees.

Its windows can't come to the front, take the keyboard or cover anything on the
desktop that is in use, whatever the program does.
"""

import ctypes
import subprocess
from ctypes import wintypes

DESKTOP = "GreylineWatch"
ALL = 0x10000000  # GENERIC_ALL
BELOW_NORMAL = 0x4000
RUNNING = 0x102  # WAIT_TIMEOUT

kernel = ctypes.WinDLL("kernel32", use_last_error=True)
user = ctypes.WinDLL("user32", use_last_error=True)


class Startup(ctypes.Structure):
    _fields_ = [
        ("cb", wintypes.DWORD),
        ("lpReserved", wintypes.LPWSTR),
        ("lpDesktop", wintypes.LPWSTR),
        ("lpTitle", wintypes.LPWSTR),
        *[(name, wintypes.DWORD) for name in ("x", "y", "cx", "cy", "chars_x", "chars_y", "fill", "dwFlags")],
        ("wShowWindow", wintypes.WORD),
        ("cbReserved2", wintypes.WORD),
        ("lpReserved2", ctypes.c_void_p),
        ("hStdInput", wintypes.HANDLE),
        ("hStdOutput", wintypes.HANDLE),
        ("hStdError", wintypes.HANDLE),
    ]


class Started(ctypes.Structure):
    _fields_ = [
        ("hProcess", wintypes.HANDLE),
        ("hThread", wintypes.HANDLE),
        ("dwProcessId", wintypes.DWORD),
        ("dwThreadId", wintypes.DWORD),
    ]


SEEN = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
user.CreateDesktopW.restype = wintypes.HANDLE
user.CreateDesktopW.argtypes = [
    wintypes.LPCWSTR,
    ctypes.c_void_p,
    ctypes.c_void_p,
    wintypes.DWORD,
    wintypes.DWORD,
    ctypes.c_void_p,
]
user.CloseDesktop.argtypes = [wintypes.HANDLE]
user.EnumDesktopWindows.argtypes = [wintypes.HANDLE, SEEN, wintypes.LPARAM]
user.GetWindowTextW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
user.IsWindowVisible.argtypes = [wintypes.HWND]
kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
kernel.CloseHandle.argtypes = [wintypes.HANDLE]


class Memory(ctypes.Structure):
    _fields_ = [
        ("length", wintypes.DWORD),
        ("load", wintypes.DWORD),
        *[(name, ctypes.c_uint64) for name in ("total", "free", "t2", "f2", "t3", "f3", "extended")],
    ]


def free_memory():
    """MB of real memory nobody uses."""
    memory = Memory()
    memory.length = ctypes.sizeof(memory)
    kernel.GlobalMemoryStatusEx(ctypes.byref(memory))
    return memory.free // 2**20


class Quiet:
    def __init__(self, command):
        self.desktop = user.CreateDesktopW(DESKTOP, None, None, 0, ALL, None)
        if not self.desktop:
            raise ctypes.WinError(ctypes.get_last_error())
        startup, started = Startup(), Started()
        startup.cb = ctypes.sizeof(startup)
        startup.lpDesktop = f"winsta0\\{DESKTOP}"
        line = ctypes.create_unicode_buffer(subprocess.list2cmdline(command))
        if not kernel.CreateProcessW(
            None, line, None, None, False, BELOW_NORMAL, None, None, ctypes.byref(startup), ctypes.byref(started)
        ):
            raise ctypes.WinError(ctypes.get_last_error())
        kernel.CloseHandle(started.hThread)
        self.process, self.pid = started.hProcess, started.dwProcessId

    def running(self):
        return kernel.WaitForSingleObject(self.process, 0) == RUNNING

    def windows(self):
        """The titles of the windows it shows on its desktop."""
        titles = []

        def seen(window, _):
            title = ctypes.create_unicode_buffer(256)
            user.GetWindowTextW(window, title, 256)
            if title.value and user.IsWindowVisible(window):
                titles.append(title.value)
            return True

        user.EnumDesktopWindows(self.desktop, SEEN(seen), 0)
        return titles

    def close(self):
        # The handle keeps the number from going to another process meanwhile.
        if self.running():
            subprocess.run(["taskkill", "/PID", str(self.pid), "/T", "/F"], capture_output=True, check=False)
        kernel.CloseHandle(self.process)
        user.CloseDesktop(self.desktop)
