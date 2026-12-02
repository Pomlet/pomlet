#!/usr/bin/env python3
"""Exercise a bridge on two explicitly supplied, disposable X displays."""

import ctypes as c
from pathlib import Path
import select
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tools'))
from word_x11 import library


class Request(c.Structure):
    _fields_ = [('type', c.c_int), ('serial', c.c_ulong), ('send_event', c.c_int),
                ('display', c.c_void_p), ('owner', c.c_ulong),
                ('requestor', c.c_ulong), ('selection', c.c_ulong),
                ('target', c.c_ulong), ('property', c.c_ulong), ('time', c.c_ulong)]


class Notify(c.Structure):
    _fields_ = Request._fields_[:4] + Request._fields_[5:]


class Property(c.Structure):
    _fields_ = Request._fields_[:4] + [('window', c.c_ulong), ('atom', c.c_ulong),
                                     ('time', c.c_ulong), ('state', c.c_int)]


class Event(c.Union):
    _fields_ = [('type', c.c_int), ('request', Request), ('notify', Notify),
                ('property', Property), ('pad', c.c_long * 24)]


x = library('X11', 'libX11.so.6')


def bind(name, result, *args):
    f = getattr(x, name)
    f.restype, f.argtypes = result, args
    return f


ptr, ul = c.c_void_p, c.c_ulong
open_display = bind('XOpenDisplay', ptr, c.c_char_p)
close = bind('XCloseDisplay', c.c_int, ptr)
root = bind('XDefaultRootWindow', ul, ptr)
atom = bind('XInternAtom', ul, ptr, c.c_char_p, c.c_int)
create = bind('XCreateSimpleWindow', ul, ptr, ul, c.c_int, c.c_int,
              c.c_uint, c.c_uint, c.c_uint, ul, ul)
select_input = bind('XSelectInput', c.c_int, ptr, ul, c.c_long)
set_owner = bind('XSetSelectionOwner', c.c_int, ptr, ul, ul, ul)
get_owner = bind('XGetSelectionOwner', ul, ptr, ul)
convert = bind('XConvertSelection', c.c_int, ptr, ul, ul, ul, ul, ul)
change = bind('XChangeProperty', c.c_int, ptr, ul, ul, ul, c.c_int, c.c_int, ptr, c.c_int)
get = bind('XGetWindowProperty', c.c_int, ptr, ul, ul, c.c_long, c.c_long,
           c.c_int, ul, c.POINTER(ul), c.POINTER(c.c_int), c.POINTER(ul),
           c.POINTER(ul), c.POINTER(ptr))
free = bind('XFree', c.c_int, ptr)
send = bind('XSendEvent', c.c_int, ptr, ul, c.c_int, c.c_long, c.POINTER(Event))
pending = bind('XPending', c.c_int, ptr)
next_event = bind('XNextEvent', c.c_int, ptr, c.POINTER(Event))
flush = bind('XFlush', c.c_int, ptr)
sync = bind('XSync', c.c_int, ptr, c.c_int)
fd = bind('XConnectionNumber', c.c_int, ptr)


class Endpoint:
    def __init__(self, name):
        self.d = open_display(name.encode())
        assert self.d, 'Cannot open fixture display'
        self.window = create(self.d, root(self.d), 0, 0, 1, 1, 0, 0, 0)
        select_input(self.d, self.window, 1 << 22)
        self.selection = self.a('CLIPBOARD')
        self.payload = b''
        self.requests = 0

    def a(self, name):
        return atom(self.d, name.encode(), 0)

    def own(self, payload):
        self.payload = payload
        set_owner(self.d, self.selection, self.window, 0)
        sync(self.d, 0)
        assert get_owner(self.d, self.selection) == self.window

    def serve(self, req):
        reply = Event()
        n = reply.notify
        n.type, n.display = 31, self.d
        n.requestor, n.selection, n.target, n.time = (
            req.requestor, req.selection, req.target, req.time)
        prop = req.property or req.target
        if req.target == self.a('TARGETS'):
            data = (ul * 2)(self.a('TARGETS'), self.a('UTF8_STRING'))
            change(self.d, req.requestor, prop, 4, 32, 0, c.cast(data, ptr), 2)
            n.property = prop
        elif req.target == self.a('UTF8_STRING'):
            data = c.create_string_buffer(self.payload)
            change(self.d, req.requestor, prop, req.target, 8, 0,
                   c.cast(data, ptr), len(self.payload))
            n.property = prop
            self.requests += 1
        send(self.d, req.requestor, 0, 0, c.byref(reply))
        flush(self.d)

    def read(self, property_):
        kind, count, remaining = ul(), ul(), ul()
        format_, data = c.c_int(), ptr()
        assert get(self.d, self.window, property_, 0, 1 << 20, 1, 0,
                   c.byref(kind), c.byref(format_), c.byref(count),
                   c.byref(remaining), c.byref(data)) == 0
        try:
            assert not remaining.value, 'Fixture property exceeded bound'
            return kind.value, c.string_at(data, count.value) if format_.value == 8 else b''
        finally:
            if data:
                free(data)
            flush(self.d)


def pump(endpoints, seconds, receiver=None):
    result = bytearray()
    incremental = False
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        for ep in endpoints:
            while pending(ep.d):
                ev = Event()
                next_event(ep.d, c.byref(ev))
                if ev.type == 30:
                    ep.serve(ev.request)
                elif ep is receiver and ev.type == 31:
                    assert ev.notify.property, 'Selection conversion refused'
                    kind, data = ep.read(ev.notify.property)
                    if kind == ep.a('INCR'):
                        incremental = True
                    else:
                        return data
                elif (ep is receiver and incremental and ev.type == 28
                      and ev.property.atom == ep.a('POMLET_FIXTURE')
                      and ev.property.state == 0):
                    kind, data = ep.read(ev.property.atom)
                    if kind == 0:  # Stale PropertyNotify preceding the INCR acknowledgement.
                        continue
                    if not data:
                        return bytes(result)
                    result.extend(data)
        select.select([fd(ep.d) for ep in endpoints], [], [], .01)
    if receiver:
        raise AssertionError('Selection transfer timed out')


def main():
    assert len(sys.argv) == 3, 'Pass two disposable X displays; never default to the host'
    endpoints = []
    try:
        endpoints = [Endpoint(name) for name in sys.argv[1:]]
        # Alternate owners repeatedly to expose feedback loops and stale claims.
        for index in range(6):
            source, dest = endpoints[::1 if index % 2 == 0 else -1]
            payload = (('Pomlet synthetic paste — λ %d\n' % index) *
                       (2000 if index >= 4 else 1)).encode()
            previous = source.requests
            source.own(payload)
            pump(endpoints, .25)
            assert source.requests == previous, 'Bridge fetched payload before paste'
            convert(dest.d, dest.selection, dest.a('UTF8_STRING'),
                    dest.a('POMLET_FIXTURE'), dest.window, 0)
            flush(dest.d)
            assert pump(endpoints, 5, dest) == payload, 'Synthetic payload mismatch'
            assert source.requests == previous + 1
        print('PASS: bidirectional Unicode, repeated ownership, lazy transfer, 66 KB INCR')
    finally:
        for ep in endpoints:
            close(ep.d)


if __name__ == '__main__':
    main()
