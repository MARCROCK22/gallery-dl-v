# This runs in a python3 process. gallery-dl sends it requests, each a line of JSON, over a pipe:
#
#   {"f": name, "a": [argument, ...]}     one of FUNCTIONS and its arguments
#
# and gets for each, on another one:
#
#   {"r": result, "c": changes}           or {"e": exception, "c": changes}
#   {"log": [logger, level, message, traceback]}    at any time
#   {"call": number, "a": [argument, ...]}          a call of a function of gallery-dl's
#
# To a call it answers {"r": result} or {"e": exception}. Until then it can send more requests.
# {"interrupt": exception} is for the function that is running, wherever it is: a Ctrl+C, or what the
# handler of a signal has raised.
#
# Values are what JSON has, or a list of a type and what is in it: see Codec.

import _thread
import binascii
import builtins
import collections
import datetime
import importlib.abc
import importlib.machinery
import json
import logging
import operator
import os
import queue
import signal
import sys
import threading
import time
import types


# --------------------------------------------------------------------
# gallery-dl's own objects

def identity(x, _=None):
    return x


def true(_, __=None):
    return True


def false(_, __=None):
    return False


class CustomNone():
    """None-style type that supports more operations than regular None"""
    __slots__ = ()

    __getattribute__ = identity
    __getitem__ = identity
    __iter__ = identity

    def __call__(self, *args, **kwargs):
        return self

    def __next__(self):
        raise StopIteration

    def __eq__(self, other):
        return other is self or other is None

    def __ne__(self, other):
        return other is not self and other is not None

    __lt__ = true
    __le__ = true
    __gt__ = false
    __ge__ = false
    __bool__ = false

    __add__ = identity
    __sub__ = identity
    __mul__ = identity
    __matmul__ = identity
    __truediv__ = identity
    __floordiv__ = identity
    __mod__ = identity

    __radd__ = identity
    __rsub__ = identity
    __rmul__ = identity
    __rmatmul__ = identity
    __rtruediv__ = identity
    __rfloordiv__ = identity
    __rmod__ = identity

    __lshift__ = identity
    __rshift__ = identity
    __and__ = identity
    __xor__ = identity
    __or__ = identity

    __rlshift__ = identity
    __rrshift__ = identity
    __rand__ = identity
    __rxor__ = identity
    __ror__ = identity

    __neg__ = identity
    __pos__ = identity
    __abs__ = identity
    __invert__ = identity

    def __len__(self):
        return 0

    __int__ = __len__
    __hash__ = __len__
    __index__ = __len__

    def __format__(self, _):
        return "None"

    def __str__(self):
        return "None"

    __repr__ = __str__


class NullDatetime(datetime.datetime):

    def __bool__(self):
        return False

    def __str__(self):
        return "[Invalid DateTime]"

    def __format__(self, format_spec):
        return "[Invalid DateTime]"


NONE = CustomNone()
NULL_DATETIME = NullDatetime(1, 1, 1)


class ExceptionFinder(importlib.abc.MetaPathFinder, importlib.abc.Loader):
    """Has gallery_dl.exception for modules that raise its exceptions, when
    there is no gallery-dl among the packages of this Python"""

    def __init__(self, module):
        self.module = module

    def find_spec(self, name, path, target=None):
        if name == "gallery_dl":
            return importlib.machinery.ModuleSpec(name, self, is_package=True)
        if name == "gallery_dl.exception":
            return importlib.machinery.ModuleSpec(name, self)

    def create_module(self, spec):
        return self.module if spec.name == "gallery_dl.exception" else None

    def exec_module(self, module):
        pass


# --------------------------------------------------------------------
# values

class GalleryDLObject():
    """An object of gallery-dl, which is of use here when it is a function"""

    def __init__(self, number, text):
        self.number = number
        self.text = text

    def __repr__(self):
        return self.text

    def __call__(self, *args):
        return SERVER.call(self.number, args)


# the objects that gallery-dl knows by their number
OBJECTS = []
NUMBERS = {}


def number_of(obj):
    number = NUMBERS.get(id(obj))
    if number is None:
        number = NUMBERS[id(obj)] = len(OBJECTS)
        OBJECTS.append(obj)
    return number


class Codec():
    """Reads and writes the values of one request

    ["l", item, ...], ["d", key, value, ...], ["s", item, ...]
        a list, dict, or set: the first one is number 0, the next one 1, ...
    ["@", n]
        the one with this number, once more
    ["t", item, ...], ["f", item, ...], ["n", name, [field, ...], item, ...]
        a tuple, a frozenset, a named tuple
    ["b", hex], ["none"]
        bytes, util.NONE
    ["dt", year, month, day, hour, minute, second, microsecond, offset],
    ["dt"], ["td", days, seconds, microseconds]
        a datetime, dt.NONE, a timedelta
    ["o", number, type name], ["i", number, type name]
        an object of Python, and one that is an iterator
    ["v", number, repr]
        an object of gallery-dl
    """

    def __init__(self):
        self.containers = []
        self.numbers = {}

    def add(self, obj):
        self.numbers[id(obj)] = len(self.containers)
        self.containers.append(obj)
        return obj

    def decode(self, x):
        if x.__class__ is not list:
            return x
        t = x[0]
        if t == "@":
            return self.containers[x[1]]
        if t == "l":
            obj = self.add([])
            obj.extend(map(self.decode, x[1:]))
            return obj
        if t == "d":
            obj = self.add({})
            for i in range(1, len(x), 2):
                key = self.decode(x[i])
                obj[key] = self.decode(x[i+1])
            return obj
        if t == "s":
            obj = self.add(set())
            obj.update(map(self.decode, x[1:]))
            return obj
        if t == "t":
            return tuple(map(self.decode, x[1:]))
        if t == "f":
            return frozenset(map(self.decode, x[1:]))
        if t == "n":
            cls = collections.namedtuple(x[1], x[2])
            return cls._make(map(self.decode, x[3:]))
        if t == "b":
            return binascii.unhexlify(x[1])
        if t == "dt":
            if len(x) == 1:
                return NULL_DATETIME
            if x[8] is None:
                return datetime.datetime(*x[1:8])
            return datetime.datetime(*x[1:8], datetime.timezone(
                datetime.timedelta(0, x[8])))
        if t == "td":
            return datetime.timedelta(*x[1:])
        if t == "none":
            return NONE
        if t == "v":
            return GalleryDLObject(x[1], x[2])
        return OBJECTS[x[1]]

    def encode(self, x):
        cls = type(x)
        if x is None or cls is bool or cls is str or cls is float:
            return x
        if isinstance(x, int):
            return int(x)
        if isinstance(x, str):
            return str.__str__(x)
        if isinstance(x, float):
            return float(x)
        if id(x) in self.numbers:
            return ["@", self.numbers[id(x)]]
        if isinstance(x, (list, dict, set)):
            self.add(x)
            return self.encode_items(x)
        if isinstance(x, tuple):
            if hasattr(x, "_fields"):
                return ["n", cls.__name__, list(x._fields),
                        *map(self.encode, x)]
            return ["t", *map(self.encode, x)]
        if isinstance(x, frozenset):
            return ["f", *map(self.encode, x)]
        if isinstance(x, bytes):
            return ["b", x.hex()]
        if isinstance(x, datetime.datetime):
            if cls.__name__ == "NullDatetime":
                return ["dt"]
            offset = x.utcoffset()
            return ["dt", x.year, x.month, x.day,
                    x.hour, x.minute, x.second, x.microsecond,
                    None if offset is None else int(offset.total_seconds())]
        if isinstance(x, datetime.timedelta):
            return ["td", x.days, x.seconds, x.microseconds]
        if cls.__name__ == "CustomNone":
            return ["none"]
        if cls is GalleryDLObject:
            return ["v", x.number]
        return ["i" if hasattr(cls, "__next__") else "o",
                number_of(x), cls.__name__]

    def encode_items(self, x):
        if isinstance(x, dict):
            res = ["d"]
            for key, value in x.items():
                res.append(self.encode(key))
                res.append(self.encode(value))
            return res
        return ["l" if isinstance(x, list) else "s", *map(self.encode, x)]

    def snapshot(self):
        return [items_of(obj) for obj in self.containers]

    def changes(self, before):
        """The lists, dicts and sets that do not have the same items as
        'before' anymore: [number, value, number, value, ...]"""
        res = []
        for number, old in enumerate(before):
            obj = self.containers[number]
            new = items_of(obj)
            if len(old) != len(new) or any(map(operator.is_not, old, new)):
                res.append(number)
                res.append(self.encode_items(obj))
        return res


def items_of(obj):
    if isinstance(obj, dict):
        items = list(obj)
        items.extend(obj.values())
        return items
    return list(obj)


def encode_exception(exc):
    number = getattr(exc, "gallery_dl_error", None)
    if number is not None:
        return {"number": number}
    try:
        message = str(exc)
    except Exception:
        message = ""
    res = {
        "name"     : exc.__class__.__name__,
        "message"  : message,
        "module"   : exc.__class__.__module__,
        # without answer(), which is the first one
        "traceback": logging.Formatter().formatException((
            exc.__class__, exc, exc.__traceback__.tb_next)),
    }

    if isinstance(exc, SystemExit):
        code = exc.code
        if code is not None and not isinstance(code, int):
            print(code, file=sys.stderr)
            code = 1
        res["exit"] = code or 0
    for cls in exc.__class__.__mro__:
        if cls.__module__ == "gallery_dl.exception":
            res["name"] = cls.__name__
            res["message"] = "" if exc.message is None else str(exc.message)
            res["target"] = str(getattr(exc, "target", None) or "")
            res["depth"] = getattr(exc, "depth", 1)
            res["status"] = getattr(exc, "status", 0)
            res["gallery_dl"] = True
            break
    return res


def decode_exception(e):
    """An error of gallery-dl's, as an exception of the class with its name"""
    cls = getattr(builtins, e["name"], None) or \
        getattr(SERVER.exception, e["name"], RuntimeError)
    # without __init__(), whose arguments are different ones
    exc = cls.__new__(cls)
    exc.args = (e["message"],)
    if cls.__module__ == "gallery_dl.exception":
        exc.message = e["message"]
    exc.gallery_dl_error = e["number"]
    return exc


# --------------------------------------------------------------------
# functions

def import_file(path):
    """Import a Python module from a filesystem path"""
    path, name = os.path.split(path)

    name, sep, ext = name.rpartition(".")
    if not sep:
        name = ext

    if path:
        path = os.path.expandvars(os.path.expanduser(path))
        sys.path.insert(0, path)
        try:
            return __import__(name)
        finally:
            del sys.path[0]
    else:
        return __import__(name.replace("-", "_"))


def load_source(name, source):
    """Make a module out of source code of gallery-dl's own"""
    module = types.ModuleType(name)
    module.exception = SERVER.exception
    module.import_file = import_file
    sys.modules[name] = module
    exec(compile(source, f"<{name}>", "exec"), module.__dict__)
    return module


def release(obj):
    """Forget the number of an object, which gallery-dl does not need anymore"""
    OBJECTS[NUMBERS.pop(id(obj))] = None


def init_jinja(opts):
    import jinja2

    if not opts:
        return jinja2.Environment()
    env = jinja2.Environment(**opts.get("environment") or {})

    if policies := opts.get("policies"):
        env.policies.update(policies)

    if path := opts.get("filters"):
        module = import_file(path).__dict__
        env.filters.update(
            module["__filters__"] if "__filters__" in module else module)

    if path := opts.get("tests"):
        module = import_file(path).__dict__
        env.tests.update(
            module["__tests__"] if "__tests__" in module else module)

    return env


ENVIRONMENTS = {}


def jinja(source, opts):
    key = repr(opts)
    if key not in ENVIRONMENTS:
        ENVIRONMENTS[key] = init_jinja(opts)
    return ENVIRONMENTS[key].from_string(source)


# a number for every hashable object, the same for equal ones
KEYS = {}

FUNCTIONS = {
    "import"  : import_file,
    "jinja"   : jinja,
    "call"    : lambda func, args, kwargs: func(*args, **kwargs),
    "getattr" : getattr,
    "getitem" : operator.getitem,
    "contains": operator.contains,
    "eq"      : operator.eq,
    "lt"      : operator.lt,
    "gt"      : operator.gt,
    "bool"    : bool,
    "iter"    : iter,
    "key"     : lambda obj: KEYS.setdefault(obj, len(KEYS)),
    "len"     : len,
    "load"    : load_source,
    "next"    : next,
    "release" : release,
    "repr"    : repr,
    "str"     : str,
    "vars"    : lambda obj: dict(vars(obj)),
}


# --------------------------------------------------------------------

class Interruptible():
    """Whether an interrupt can end what the main thread does"""

    def __init__(self, server, allowed):
        self.server = server
        self.allowed = allowed
        self.is_main = threading.current_thread() is threading.main_thread()

    def __enter__(self):
        if self.is_main:
            self.before = self.server.interruptible
            self.server.interruptible = self.allowed
            try:
                self.server.check()
            except BaseException:
                self.server.interruptible = self.before
                raise

    def __exit__(self, *exc_info):
        if self.is_main:
            self.server.interruptible = self.before


class Server(logging.Handler):

    def __init__(self, requests, output, exception):
        logging.Handler.__init__(self)
        self.requests = requests
        self.output = output
        self.output_lock = threading.Lock()
        self.exception = exception
        self.queue = queue.Queue()
        # the queues of the calls that wait for their results, and the one of run()
        self.queues = [self.queue]
        self.queues_lock = threading.Lock()
        self.call_lock = threading.RLock()
        self.busy = False
        self.interrupted = None
        self.interruptible = False

    def send(self, reply):
        data = json.dumps(reply, separators=(",", ":")).encode() + b"\n"
        with self.output_lock:
            self.output.write(data)
            self.output.flush()

    def emit(self, record):
        try:
            self.send({"log": [
                record.name,
                record.levelno,
                record.getMessage(),
                logging.Formatter().formatException(record.exc_info)
                if record.exc_info else "",
            ]})
        except Exception:
            self.handleError(record)

    def read(self):
        for line in self.requests:
            if line.startswith(b'{"interrupt"'):
                self.interrupt(json.loads(line)["interrupt"])
                continue
            if line.startswith(b'{"f"'):
                # an earlier interrupt was for an earlier request
                self.interrupted = None
            with self.queues_lock:
                self.queues[-1].put(line)
        # gallery-dl has ended, and nobody waits for what is still running
        if self.busy:
            os._exit(1)
        self.queue.put(None)

    def interrupt(self, error):
        self.interrupted = error
        self.wake()
        threading.Thread(target=self.insist, args=(error,), daemon=True).start()

    def wake(self):
        """End what the main thread waits for, and make it call on_signal()"""
        if hasattr(signal, "pthread_kill"):
            signal.pthread_kill(
                threading.main_thread().ident, signal.SIGINT)
        else:
            _thread.interrupt_main()

    def insist(self, error):
        # A signal that arrives right before the main thread starts to wait
        # does not end that
        while True:
            time.sleep(0.05)
            if self.interrupted is not error or not self.busy:
                break
            self.wake()

    def on_signal(self, signum, frame):
        # On a terminal, Ctrl+C is for both processes. gallery-dl decides
        self.check()

    def check(self):
        if self.interrupted is not None and self.interruptible:
            error = self.interrupted
            self.interrupted = None
            raise decode_exception(error)

    def run(self):
        threading.Thread(target=self.read, daemon=True).start()
        while line := self.queue.get():
            self.busy = True
            self.send(self.answer(json.loads(line)))
            self.busy = False

    def call(self, number, args):
        """Call a function of gallery-dl's, from any thread"""
        with Interruptible(self, False), self.call_lock:
            lines = queue.Queue()
            with self.queues_lock:
                self.queues.append(lines)
            try:
                codec = Codec()
                self.send({"call": number,
                           "a": [codec.encode(x) for x in args]})
                while True:
                    reply = json.loads(lines.get())
                    if "f" not in reply:
                        break
                    self.send(self.answer(reply))
            finally:
                with self.queues_lock:
                    self.queues.pop()
                    while not lines.empty():
                        self.queues[-1].put(lines.get())

        if threading.current_thread() is threading.main_thread():
            self.check()
        if "e" in reply:
            raise decode_exception(reply["e"])
        return Codec().decode(reply["r"])

    def answer(self, request):
        codec = Codec()
        args = [codec.decode(x) for x in request["a"]]
        before = codec.snapshot()
        reply = {}
        try:
            with Interruptible(self, True):
                result = FUNCTIONS[request["f"]](*args)
        except BaseException as exc:
            reply["e"] = encode_exception(exc)
        else:
            reply["r"] = codec.encode(result)
        reply["c"] = codec.changes(before)

        for fp in (sys.stdout, sys.stderr):
            try:
                fp.flush()
            except Exception:
                pass
        return reply


def main(requests, output, exception_source):
    global SERVER
    exception = types.ModuleType("gallery_dl.exception")
    exec(exception_source, exception.__dict__)
    SERVER = Server(requests, output, exception)
    sys.meta_path.append(ExceptionFinder(exception))

    # gallery-dl decides which messages are shown
    logging.root.addHandler(SERVER)
    logging.root.setLevel(1)
    signal.signal(signal.SIGINT, SERVER.on_signal)

    SERVER.run()
