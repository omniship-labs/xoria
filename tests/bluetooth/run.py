#!/usr/bin/env python3
"""Runs the Bluetooth program (native/bluetooth) the way the game does and
checks what it says.

    python3 tests/bluetooth/run.py <the program>            with a fake phone (Linux)
    python3 tests/bluetooth/run.py <the program> --start    only that it starts, answers
                                                            and stops (Windows too)
    python3 tests/bluetooth/run.py <the program> --start --pipe   the same through its
                                                            input and output (Mac)

The fake phone needs python3-dbus, python3-gi and dbus-daemon.
"""

import base64
import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
TOKEN = "0123456789abcdef"


class Game:
    """The game's end of the line (net/bluetooth_helper.gd)."""

    def __init__(self, program, env):
        server = socket.create_server(("127.0.0.1", 0))
        server.settimeout(20)
        port = server.getsockname()[1]
        self.program = subprocess.Popen(program, env={**env, "XORIA_BLUETOOTH": f"{port} {TOKEN}"})
        self.line, _ = server.accept()
        server.close()
        self.line.settimeout(10)
        self.lines = self.line.makefile("r", encoding="utf-8")
        assert self.hear() == {"op": "hello", "token": TOKEN}
        self.say(op="hello")
        assert self.hear() == {"op": "ready", "features": ["ble"]}

    def say(self, **msg):
        self.line.sendall((json.dumps(msg) + "\n").encode())

    def hear(self):
        return json.loads(self.lines.readline())

    def data(self, link):
        msg = self.hear()
        assert (msg["op"], msg["link"]) == ("ble_data", link), msg
        return base64.b64decode(msg["data"])

    def leave(self):
        """The program ends by itself when the game does."""
        self.lines.close()
        self.line.close()
        assert self.program.wait(timeout=10) == 0, self.program.returncode


class PipedGame(Game):
    """The same on the Mac: through the program's input and output."""

    def __init__(self, program):
        self.program = subprocess.Popen(program, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.lines = self.program.stdout
        # Readline has no time limit of its own.
        limit = threading.Timer(20, self.program.kill)
        limit.daemon = True
        limit.start()
        self.say(op="hello")
        assert self.hear() == {"op": "ready", "features": ["ble"]}

    def say(self, **msg):
        self.program.stdin.write((json.dumps(msg) + "\n").encode())
        self.program.stdin.flush()

    def leave(self):
        self.program.stdin.close()
        assert self.program.wait(timeout=10) == 0, self.program.returncode


def start_only(program, piped):
    game = PipedGame(program) if piped else Game(program, dict(os.environ))
    game.say(op="ble_start", token="000000000000")
    said = game.hear()
    print("Bluetooth here:", said)
    assert said["op"] == "ble_state", said
    game.say(op="ble_close")
    game.leave()


def with_phone(program, kind):
    with tempfile.TemporaryDirectory() as tmp:
        conf = os.path.join(tmp, "bus.conf")
        address = f"unix:path={tmp}/bus"
        with open(conf, "w", encoding="utf-8") as f:
            f.write(f"""<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><listen>{address}</listen><auth>EXTERNAL</auth><policy context="default">
<allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>""")
        env = {**os.environ, "DBUS_SYSTEM_BUS_ADDRESS": address, "FAKE_PHONE": kind}
        bus = subprocess.Popen(["dbus-daemon", f"--config-file={conf}", "--nofork"])
        phone = None
        try:
            while not os.path.exists(f"{tmp}/bus"):
                time.sleep(0.02)
            phone = subprocess.Popen([os.environ.get("PYTHON_DBUS", "/usr/bin/python3"), os.path.join(HERE, "fake_phone.py")],
                                     env=env, stdout=subprocess.PIPE, text=True)
            assert phone.stdout.readline() == "ready\n"
            talk(Game(program, env))
        finally:
            if phone:
                phone.kill()
            bus.kill()


def talk(game):
    game.say(op="ble_start", token="ffffffffffff")
    assert game.hear() == {"op": "ble_state", "state": "on"}
    up = game.hear()
    assert up["op"] == "ble_up", up
    link = up["link"]
    assert json.loads(game.data(link))["name"] == "Fake phone"
    # Short, in one piece, and long: each comes back whole and in order.
    messages = [b"{}", b"x" * 181, b"y" * 182, bytes(range(256)) * 30]
    for message in messages:
        game.say(op="ble_send", link=link, data=base64.b64encode(message).decode())
    for message in messages:
        assert game.data(link) == message
    # The phone walks away and comes back: a new link.
    game.say(op="ble_send", link=link, data=base64.b64encode(b'{"t":"bye"}').decode())
    assert game.hear() == {"op": "ble_down", "link": link}
    again = game.hear()
    assert again["op"] == "ble_up" and again["link"] != link, again
    assert json.loads(game.data(again["link"]))["name"] == "Fake phone"
    game.say(op="ble_close")
    assert game.hear() == {"op": "ble_down", "link": again["link"]}
    game.leave()


if __name__ == "__main__":
    program = os.path.abspath(sys.argv[1])
    if "--start" in sys.argv:
        start_only(program, "--pipe" in sys.argv)
    else:
        for each in ["android", "iphone", "renamed"]:
            with_phone(program, each)
            print("ok", each)
