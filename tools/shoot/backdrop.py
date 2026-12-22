"""Show the staged desktop (make_backdrop.py) full screen on the primary monitor.

It's an ordinary, non-topmost window, so the launcher sits above it when focused and the
fox's always-on-top overlays above both; the taskbar stays visible. Esc closes it.

    python tools/shoot/backdrop.py build/shoot/backdrop.png
"""
import ctypes
import sys
import tkinter as tk

ctypes.windll.shcore.SetProcessDpiAwareness(2)
root = tk.Tk()
root.title("Focus Fox backdrop")
img = tk.PhotoImage(file=sys.argv[1] if len(sys.argv) > 1 else "build/shoot/backdrop.png")
root.overrideredirect(True)
root.geometry(f"{img.width()}x{img.height()}+0+0")
tk.Label(root, image=img, borderwidth=0, highlightthickness=0, cursor="arrow").pack()
root.bind("<Escape>", lambda _e: root.destroy())
root.lift()
root.focus_force()
root.mainloop()
