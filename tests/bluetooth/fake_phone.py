"""A phone with Xoria's nearby screen open, as Linux's Bluetooth service
(BlueZ) shows it, for tests/bluetooth/run.py. It takes BlueZ's place on a
private D-Bus, so no radio, no real BlueZ and no other device is touched.

The phone says hello once it is connected to, and answers every message with
the same message. FAKE_PHONE picks how it advertises: "android" (its token in
the service's data), "iphone" (its token in its name) or "renamed" (neither,
as when the computer already knows the iPhone by the name its owner gave it).
"""

import json
import os
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

SERVICE = "8f3a1c20-6b5e-4d7a-9c41-2e7b0d5a6f10"
INBOX = "8f3a1c21-6b5e-4d7a-9c41-2e7b0d5a6f10"
OUTBOX = "8f3a1c22-6b5e-4d7a-9c41-2e7b0d5a6f10"
PROPS = "org.freedesktop.DBus.Properties"
ADAPTER = "/org/bluez/hci0"
PHONE = ADAPTER + "/dev_5A_11_22_33_44_55"
MTU = 185
HELLO = {"t": "hello", "protocol": 1, "id": "p-fake-phone", "name": "Fake phone"}

kind = os.environ.get("FAKE_PHONE", "android")


class Thing(dbus.service.Object):
    """An object with one BlueZ interface and its properties."""

    def __init__(self, bus, path, iface, props):
        super().__init__(bus, path)
        self.iface, self.props = iface, props

    def set(self, **changed):
        self.props.update(changed)
        self.PropertiesChanged(self.iface, dbus.Dictionary(changed, signature="sv"), [])
        if changed.get("Discovering"):
            GLib.timeout_add(100, found)

    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, _iface, name):
        return self.props[name]

    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, _iface):
        return dbus.Dictionary(self.props, signature="sv")

    @dbus.service.method(PROPS, in_signature="ssv")
    def Set(self, _iface, name, value):
        self.set(**{str(name): value})

    @dbus.service.signal(PROPS, signature="sa{sv}as")
    def PropertiesChanged(self, _iface, _changed, _gone):
        pass


class Adapter(Thing):
    @dbus.service.method("org.bluez.Adapter1", in_signature="a{sv}")
    def SetDiscoveryFilter(self, wanted):
        print("filter", [str(u) for u in wanted.get("UUIDs", [])], flush=True)

    @dbus.service.method("org.bluez.Adapter1")
    def StartDiscovery(self):
        if self.props["Discovering"]:
            raise dbus.DBusException("Operation already in progress", name="org.bluez.Error.InProgress")
        self.set(Discovering=True)

    @dbus.service.method("org.bluez.Adapter1")
    def StopDiscovery(self):
        if not self.props["Discovering"]:
            raise dbus.DBusException("No discovery started", name="org.bluez.Error.Failed")
        self.set(Discovering=False)


class Phone(Thing):
    @dbus.service.method("org.bluez.Device1")
    def Connect(self):
        self.set(Connected=True)
        for thing in gatt:
            root.InterfacesAdded(thing.path_, {thing.iface: dbus.Dictionary(thing.props, signature="sv")})
        self.set(ServicesResolved=True)

    @dbus.service.method("org.bluez.Device1")
    def Disconnect(self):
        print("hung up", flush=True)
        self.set(Connected=False, ServicesResolved=False)


class Inbox(Thing):
    partial = b""

    @dbus.service.method("org.bluez.GattCharacteristic1", in_signature="aya{sv}")
    def WriteValue(self, value, options):
        chunk = bytes(value)
        assert len(chunk) <= MTU - 3, len(chunk)
        assert options.get("type", "request") == "request", options
        self.partial += chunk[1:]
        if chunk[0] == 0:
            whole, self.partial = self.partial, b""
            if whole == b'{"t":"bye"}':
                # The phone walks away.
                phone.set(Connected=False, ServicesResolved=False)
            else:
                say(whole)


class Outbox(Thing):
    @dbus.service.method("org.bluez.GattCharacteristic1")
    def StartNotify(self):
        self.set(Notifying=True)
        GLib.idle_add(lambda: say(json.dumps(HELLO).encode()) or False)

    @dbus.service.method("org.bluez.GattCharacteristic1")
    def StopNotify(self):
        self.set(Notifying=False)


class Root(dbus.service.Object):
    @dbus.service.method("org.freedesktop.DBus.ObjectManager", out_signature="a{oa{sa{sv}}}")
    def GetManagedObjects(self):
        shown = [adapter] + ([phone] if adapter.props["Discovering"] else []) + \
            (gatt if phone.props["ServicesResolved"] else [])
        return {t.path_: {t.iface: dbus.Dictionary(t.props, signature="sv")} for t in shown}

    @dbus.service.signal("org.freedesktop.DBus.ObjectManager", signature="oa{sa{sv}}")
    def InterfacesAdded(self, _path, _what):
        pass


def say(message):
    """Notifies the message in pieces of at most MTU - 3 bytes."""
    size = MTU - 4
    pieces = [message[i:i + size] for i in range(0, len(message), size)] or [b""]
    for i, piece in enumerate(pieces):
        more = 1 if i + 1 < len(pieces) else 0
        outbox.set(Value=dbus.Array(bytes([more]) + piece, signature="y"))


def found():
    root.InterfacesAdded(PHONE, {phone.iface: dbus.Dictionary(phone.props, signature="sv")})
    return False


def advertise():
    """A phone keeps advertising: BlueZ says so by its signal strength."""
    if adapter.props["Discovering"] and not phone.props["Connected"]:
        phone.set(RSSI=dbus.Int16(-40 - GLib.random_int_range(0, 9)))
    return True


def made(cls, path, iface, props):
    thing = cls(bus, path, "org.bluez." + iface, props)
    thing.path_ = dbus.ObjectPath(path)
    return thing


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SystemBus()
root = Root(bus, "/")
adapter = made(Adapter, ADAPTER, "Adapter1", {
    "Address": "00:11:22:33:44:55", "AddressType": "public", "Name": "test", "Alias": "test",
    "Powered": True, "Discovering": False, "Modalias": "usb:v1D6Bp0246d0540",
    "UUIDs": dbus.Array([], signature="s")})
name = {"android": "Pixel", "iphone": "Xab12cd34", "renamed": "Somebody's iPhone"}[kind]
about = {
    "Address": "5A:11:22:33:44:55", "AddressType": "random", "Name": name, "Alias": name,
    "Adapter": dbus.ObjectPath(ADAPTER), "Paired": False, "Connected": False, "Trusted": False,
    "Blocked": False, "LegacyPairing": False, "ServicesResolved": False, "RSSI": dbus.Int16(-40),
    "UUIDs": dbus.Array([SERVICE], signature="s")}
if kind == "android":
    about["ServiceData"] = dbus.Dictionary(
        {SERVICE: dbus.Array(b"ab12cd34ef56", signature="y", variant_level=1)}, signature="sv")
phone = made(Phone, PHONE, "Device1", about)
SERVED = PHONE + "/service0010"
service = made(Thing, SERVED, "GattService1", {
    "UUID": SERVICE, "Primary": True, "Device": dbus.ObjectPath(PHONE)})
inbox = made(Inbox, SERVED + "/char0011", "GattCharacteristic1", {
    "UUID": INBOX, "Service": dbus.ObjectPath(SERVED), "Flags": dbus.Array(["write"], signature="s"),
    "MTU": dbus.UInt16(MTU)})
outbox = made(Outbox, SERVED + "/char0013", "GattCharacteristic1", {
    "UUID": OUTBOX, "Service": dbus.ObjectPath(SERVED), "Flags": dbus.Array(["notify"], signature="s"),
    "Notifying": False, "MTU": dbus.UInt16(MTU)})
gatt = [service, inbox, outbox]
owned = dbus.service.BusName("org.bluez", bus)
GLib.timeout_add(300, advertise)
print("ready", flush=True)
try:
    GLib.MainLoop().run()
except KeyboardInterrupt:
    sys.exit(0)
