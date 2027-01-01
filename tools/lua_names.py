"""The names a Lua 5.1 file uses, read from its text without running it (step S.1, ADR 0023). Standard library only.

`names_of(text)` parses the whole file (a small recursive descent parser, no regular expression on the code), follows the
locals by their scope, and returns a `Names`:

  defines    {name: line}   what the file puts on the addon's private namespace: `ns.X = ...`, `function ns.X()`
  uses       {name: line}   what it reads from there, first line: `ns.X`, `ns.X.y`, `ns.X:y()`, `local X = ns.X`, `ns.modules.X`
  modules    {name: line}   what it registers in `ns.modules`
  globals    {name: line}   the names that are no local of the file: the Lua library and the game. `_G.X` is the global X;
                            `_G` stays `_G` when it is used in any other way
  safe       {name: line}   the functions called on azeroth-lib's Safe ("Call" in `Safe.Call("UnitName")`)
  methods    {name: line}   the names called with a colon, on any object
  libraries  {name: line}   the libraries asked with LibStub("...")
  unplaced   [(line, why)]  what the file does with the namespace that cannot be followed: `ns[key]`, `ns` given to a function,
                            kept under another name or returned, `...` of the file read in another way than `local A, ns = ...`

The namespace is the second name of `local A, ns = ...` at the top of the file, whatever it is called. Comments and strings are
no code: a name in them is not seen. A file that is not Lua 5.1 raises LuaSyntaxError with its line.

Used by tools/check_layers.py, which also runs the self-test.
"""
import re

KEYWORDS = frozenset("and break do else elseif end false for function if in local nil not or repeat return then true until "
                     "while".split())
TOKEN = re.compile(r"""(?P<skip>\s+|--\[(?P<c>=*)\[.*?\](?P=c)\]|--[^\n]*)
    |(?P<string>\[(?P<s>=*)\[.*?\](?P=s)\]|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')
    |(?P<name>[A-Za-z_]\w*)
    |(?P<number>0[xX][0-9A-Fa-f]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)
    |(?P<op>\.\.\.|\.\.|[=~<>]=|[-+*/%^\#<>=(){}\[\];:,.])""", re.S | re.X)
BINARY = frozenset(("+", "-", "*", "/", "%", "^", "..", "==", "~=", "<", ">", "<=", ">=", "and", "or"))
BLOCK_END = frozenset(("end", "else", "elseif", "until", "<eof>"))
SAFE = "AzerothLib-Safe-1.0"
LOCAL, NAMESPACE, SAFE_LIB = "local", "namespace", "safe"


class LuaSyntaxError(Exception):
    pass


class Names:
    def __init__(self):
        self.defines, self.uses, self.modules, self.globals = {}, {}, {}, {}
        self.safe, self.methods, self.libraries, self.unplaced = {}, {}, {}, []


def tokenize(text):
    """[(kind, text, line)], with an end mark."""
    out, pos, line = [], 0, 1
    while pos < len(text):
        m = TOKEN.match(text, pos)
        if not m:
            raise LuaSyntaxError(f"line {line}: unexpected {text[pos:pos + 10]!r}")
        value, kind = m.group(0), m.lastgroup
        if m.group("skip") is None:
            kind = next(k for k in ("string", "name", "number", "op") if m.group(k) is not None)
            if kind == "name" and value in KEYWORDS:
                kind = "keyword"
            out.append((kind, value, line))
        line += value.count("\n")
        pos = m.end()
    out.append(("end", "<eof>", line))
    return out


class _Parser:
    def __init__(self, text):
        self.tokens, self.i, self.out = tokenize(text), 0, Names()
        self.scopes, self.depth = [], 0        # depth: how many functions we are in; 0 is the file itself

    # tokens
    def peek(self, ahead=0):
        return self.tokens[min(self.i + ahead, len(self.tokens) - 1)]

    def next(self):
        token = self.tokens[self.i]
        self.i += 1
        return token

    def is_(self, value, ahead=0):
        kind, text, _ = self.peek(ahead)
        return text == value and kind != "string"

    def accept(self, value):
        if self.is_(value):
            self.i += 1
            return True
        return False

    def expect(self, value):
        if not self.accept(value):
            raise LuaSyntaxError(f"line {self.peek()[2]}: expected {value!r}, got {self.peek()[1]!r}")

    def name(self):
        kind, text, line = self.next()
        if kind != "name":
            raise LuaSyntaxError(f"line {line}: expected a name, got {text!r}")
        return text

    # scopes
    def declare(self, name, kind=LOCAL):
        self.scopes[-1][name] = kind

    def kind_of(self, name):
        for scope in reversed(self.scopes):
            if name in scope:
                return scope[name]
        return None

    def note(self, where, name, line):
        where.setdefault(name, line)

    def unplaced(self, line, why):
        self.out.unplaced.append((line, why))

    # blocks and statements
    def chunk(self):
        self.block()
        if not self.is_("<eof>"):
            raise LuaSyntaxError(f"line {self.peek()[2]}: unexpected {self.peek()[1]!r}")
        return self.out

    def block(self, names=()):
        self.scopes.append({})
        for name in names:
            self.declare(name)
        self.statements()
        self.scopes.pop()

    def statements(self):
        while self.peek()[1] not in BLOCK_END or self.peek()[0] == "string":
            last = self.is_("return") or self.is_("break")
            self.statement()
            self.accept(";")
            if last:
                break

    def statement(self):
        if self.accept("if"):
            self.expression()
            self.expect("then")
            self.block()
            while self.accept("elseif"):
                self.expression()
                self.expect("then")
                self.block()
            if self.accept("else"):
                self.block()
            self.expect("end")
        elif self.accept("while"):
            self.expression()
            self.expect("do")
            self.block()
            self.expect("end")
        elif self.accept("do"):
            self.block()
            self.expect("end")
        elif self.accept("for"):
            names = [self.name()]
            if self.accept("="):
                self.expressions()
            else:
                while self.accept(","):
                    names.append(self.name())
                self.expect("in")
                self.expressions()
            self.expect("do")
            self.block(names)
            self.expect("end")
        elif self.accept("repeat"):
            self.scopes.append({})     # the condition of `until` still sees the locals of the block
            self.statements()
            self.expect("until")
            self.expression()
            self.scopes.pop()
        elif self.accept("function"):
            self.function_statement()
        elif self.accept("local"):
            if self.accept("function"):
                self.declare(self.name())
                self.body()
            else:
                self.local_statement()
        elif self.accept("return"):
            if self.peek()[1] not in BLOCK_END and not self.is_(";"):
                self.expressions()
        elif not self.accept("break"):
            self.expression_statement()

    def function_statement(self):
        _, first, line = self.peek()
        path, method = [self.name()], False
        while self.is_(".") or self.is_(":"):
            method = self.next()[1] == ":"
            path.append(self.name())
            if method:
                break
        kind = self.kind_of(first)
        if kind == NAMESPACE:
            self.namespace_path(path[1:], line, target=True)
        elif kind is None:
            self.note(self.out.globals, first, line)
        self.body(method)

    def body(self, method=False):
        self.expect("(")
        names = ["self"] if method else []
        while not self.accept(")"):
            if not self.accept("..."):
                names.append(self.name())
            self.accept(",")
        self.depth += 1
        self.block(names + ["arg"])
        self.depth -= 1
        self.expect("end")

    def local_statement(self):
        names = [self.name()]
        while self.accept(","):
            names.append(self.name())
        kinds = {}
        if self.accept("="):
            if self.depth == 0 and self.is_("...") and self.peek(1)[1] not in BINARY and not self.is_(",", 1):
                self.next()                          # local ADDON, ns = ...
                if len(names) > 1:
                    kinds[names[1]] = NAMESPACE
            else:
                for i, value in enumerate(self.expressions()):
                    if value == SAFE_LIB and i < len(names):
                        kinds[names[i]] = SAFE_LIB
        for name in names:                           # visible only from the next statement on
            self.declare(name, kinds.get(name, LOCAL))

    def expression_statement(self):
        targets = [self.suffixed(True)]
        while self.accept(","):
            targets.append(self.suffixed(True))
        if self.accept("="):
            for target in targets:
                target(True)
            self.expressions()
        else:
            for target in targets:
                target(False)

    # expressions
    def expressions(self):
        kinds = [self.expression()]
        while self.accept(","):
            kinds.append(self.expression())
        return kinds

    def expression(self):
        kind = self.operand()
        while self.peek()[1] in BINARY and self.peek()[0] != "string":
            self.next()
            self.operand()
            kind = None
        return kind

    def operand(self):
        while self.peek()[1] in ("not", "-", "#") and self.peek()[0] != "string":
            self.next()
        token, text, line = self.peek()
        if token in ("string", "number") or text in ("nil", "true", "false"):
            self.next()
        elif text == "...":
            self.next()
            if self.depth == 0:
                self.unplaced(line, "'...' of the file is read in another way than `local ADDON, ns = ...`")
        elif text == "{":
            self.table()
        elif self.accept("function"):
            self.body()
        else:
            return self.suffixed(False)
        return None

    def table(self):
        self.expect("{")
        while not self.accept("}"):
            if self.accept("["):
                self.expression()
                self.expect("]")
                self.expect("=")
            elif self.peek()[0] == "name" and self.is_("=", 1):
                self.next()
                self.next()
            self.expression()
            if not self.accept(","):
                self.accept(";")

    def suffixed(self, statement):
        """A name or a (...) with what follows it. As the start of a statement it may be the target of an assignment: then
        it returns a function that is told whether it is one."""
        kind, text, line = self.peek()
        value = None
        static, whole = [], True                     # the .a.b after the name, while nothing else comes between
        if self.accept("("):
            self.expression()
            self.expect(")")
            first, base = None, LOCAL
        else:
            first = self.name()
            base = self.kind_of(first)
        called = False
        while True:
            if self.is_("."):
                self.next()
                field = self.name()
                if whole:
                    static.append(field)
            elif self.is_(":"):
                whole = False
                self.next()
                _, method, at = self.peek()
                self.name()
                self.note(self.out.methods, method, at)
                self.arguments()
                called = True
            elif self.is_("["):
                whole = False
                self.next()
                self.expression()
                self.expect("]")
            elif self.is_("(") or self.is_("{") or self.peek()[0] == "string":
                if first == "LibStub" and base is None and not static and not called:
                    value = self.library(line)
                if base == SAFE_LIB and len(static) == 1 and whole:
                    self.note(self.out.safe, static[0], line)
                whole = False
                self.arguments()
                called = True
            else:
                break

        def settle(target):
            if base == NAMESPACE:
                self.namespace_path(static, line, target and whole)
            elif base == SAFE_LIB and not static:
                self.unplaced(line, "azeroth-lib's Safe is kept under another name or given away")
            elif base is None:
                if first == "_G" and static:
                    self.note(self.out.globals, static[0], line)
                else:
                    self.note(self.out.globals, first, line)
        if statement:
            return settle
        settle(False)
        return value

    def library(self, line):
        """LibStub("name"): notes the name; says whether it is azeroth-lib's Safe, when nothing follows the call."""
        opening = 1 if self.is_("(") else 0
        kind, text, _ = self.peek(opening)
        if kind != "string":
            return None
        self.note(self.out.libraries, text[1:-1], line)
        if text[1:-1] != SAFE:
            return None
        after = opening + 1
        while opening and not self.is_(")", after):
            after += 1
        after += opening
        return None if self.peek(after)[1] in (".", ":", "[", "(") else SAFE_LIB

    def arguments(self):
        if self.peek()[0] == "string":
            self.next()
        elif self.is_("{"):
            self.table()
        else:
            self.expect("(")
            if not self.accept(")"):
                self.expressions()
                self.expect(")")

    def namespace_path(self, path, line, target):
        """`path` is what follows the namespace: the [X] of `ns.X`, the [modules, X] of `ns.modules.X`."""
        if not path:
            return self.unplaced(line, "the namespace is indexed with a value, kept under another name or given away")
        name = path[0]
        if name != "modules":
            return self.note(self.out.defines if target and len(path) == 1 else self.out.uses, name, line)
        if len(path) > 1:
            return self.note(self.out.modules if target and len(path) == 2 else self.out.uses, path[1], line)
        if not target and not (self.is_("or") and self.is_("{", 1) and self.is_("}", 2)):   # ns.modules = ns.modules or {}
            self.unplaced(line, "ns.modules is read without the name of a part")


def names_of(text):
    if text.startswith("\ufeff"):
        text = text[1:]
    return _Parser(text).chunk()


# --- self-test ----------------------------------------------------------------------------------------------------

def self_test(problems):
    def expect(label, text, **wanted):
        try:
            found = names_of(text)
        except LuaSyntaxError as e:
            problems.append(f"tools/lua_names.py: {label}: {e}")
            return
        for field in ("defines", "uses", "modules", "globals", "safe", "methods", "libraries"):
            got, want = sorted(getattr(found, field)), sorted(wanted.get(field, []))
            if field in wanted and got != want:
                problems.append(f"tools/lua_names.py: {label}: {field} is {got}, expected {want}")
        if bool(found.unplaced) != bool(wanted.get("unplaced")):
            problems.append(f"tools/lua_names.py: {label}: unplaced is {found.unplaced}")

    head = "local ADDON, ns = ...\n"
    expect("definitions", head + "local A = {}\nns.A, ns.modules = A, ns.modules or {}\nns.modules.A = A\nfunction ns.B() end\n",
           defines=["A", "B"], modules=["A"], uses=[], globals=[])
    expect("uses", head + "local C = ns.C\nns.D.x = 1\nfunction ns.E.f() end\nreturn ns.F:g(ns.modules.G.h), ns.H.i.j\n",
           uses=["C", "D", "E", "F", "G", "H"], defines=[], methods=["g"])
    expect("comments and strings", head + "-- ns.A\n--[[ ns.B\nns.C ]] local x = \"ns.D\" .. 'ns.E' .. [[ns.F]] .. [==[ ]] ns.G ]==]\n",
           uses=[], globals=[])
    expect("another name of the namespace", "local _, private = ...\nlocal ns = {}\nns.A = private.B\n", uses=["B"], defines=[])
    expect("a local that hides the namespace", head + "local function f(ns) return ns.A end\ndo local ns = {} ns.B = 1 end\nns.C = f\n",
           uses=[], defines=["C"])
    expect("globals", head + "local t = UnitName('player')\nlocal min = math.min\nfor i, UnitLevel in ipairs(t) do min(i, UnitLevel) end\n"
           "UnitLevel = { UnitClass = 1, [UnitRace] = t.UnitGUID }\nlocal time = time()\n",
           globals=["UnitName", "math", "ipairs", "UnitLevel", "UnitRace", "time"])
    expect("the globals table", "local x = _G.UnitName\nlocal y = _G['a']\n", globals=["UnitName", "_G"])
    expect("the scope of repeat", "repeat local done = f() until done\nreturn done\n", globals=["f", "done"])
    expect("Safe", "local Safe, Other = LibStub(\"AzerothLib-Safe-1.0\"), LibStub('X', true)\nlocal a = Safe.Call('UnitName')\n"
           "if Safe.IsSecret(a) then Other.Call() end\n", safe=["Call", "IsSecret"], libraries=["AzerothLib-Safe-1.0", "X"])
    expect("calls without brackets", head + "ns.L 'x' . y = ns.M { ns.N }\n", uses=["L", "M", "N"])
    expect("numbers, operators and nesting", head + "local a = -0x1F ^ 2 .. 1e-3 .. .5 .. #ns.A\nif not (a ~= 3 and ns.B) then return function(...)"
           " return select('#', ...) end end\n", uses=["A", "B"], globals=["select"])
    for label, code in {
        "an index by value": "local x = ns[name]\n", "the namespace given away": "f(ns)\n", "another name": "local other = ns\n",
        "the namespace returned": "return ns\n", "the modules by value": "local m = ns.modules[name]\n",
        "the modules under another name": "local m = ns.modules\n",
    }.items():
        expect(label, head + code, unplaced=True)
    expect("the varargs of the file", "local ns = select(2, ...)\nns.A = 1\n", unplaced=True)
    expect("Safe given away", "local Safe = LibStub('AzerothLib-Safe-1.0')\nlocal S = Safe\n", unplaced=True)
    for code in ("local = 1", "if x then", "x = = 1", "f("):
        try:
            names_of(code)
            problems.append(f"tools/lua_names.py: {code!r} was accepted")
        except LuaSyntaxError:
            pass
