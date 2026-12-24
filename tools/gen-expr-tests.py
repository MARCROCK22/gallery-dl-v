#!/usr/bin/env python3
"""Generates the tables of the tests of gallery_dl/expr with what CPython 3.10 makes of them:

    TZ=UTC python3 -I tools/gen-expr-tests.py

- eval.json: expressions with the repr() of their value, or with their exception
- format.json: values and format specifications with the result of format()
- syntax.json: expressions that do not compile with their SyntaxError
"""

import datetime
import json
import os
import re
import sys
import urllib.parse
import warnings

TESTDATA = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "gallery_dl", "expr", "testdata")

# the names that the expressions use
NAMES = r"""
{
    "a": 5, "b": 2, "c": -7, "z": 0, "f": 2.5, "s": "Hello World", "u": "Ünïcödé ß ǆ",
    "e": "", "l": [3, 1, 2], "t": ("x", 1, None), "n": None, "yes": True, "no": False,
    "d": {"id": 12345, "name": "foo bar", "tags": ["cat", "dog"], "nested": {"k": [1, {"x": "y"}]}},
    "date": datetime(2010, 1, 2, 3, 4, 5), "delta": timedelta(days=3, hours=5, seconds=7),
    "by": b"ab\x00\xffc", "big": 123456789012345678901234567890, "extension": "jpg",
    "width": 1920, "height": 1080, "tags": ["cat", "blue sky", "1girl"], "score": 42,
    "url": "https://user:pw@www.Example.org:8080/path/file.jpg;p?a=1&b=2&a=3&c=#frag",
}
"""

EVAL = r'''
# literals
0
00
0_0
1_000_000
0xff
0XdEaD_bEeF
0o17
0b1010_1010
123456789012345678901234567890
9223372036854775807
9223372036854775808
-9223372036854775808
1.
.5
1.5e3
1E-7
1_0.2_5e1_0
1e400
1e16
1e15
123456789.123456789
0.1
1e-5
0.0001
5e-324
1.7976931348623157e308
2j
1+2j
'a'
"a'b"
'a"b'
"a'b\"c"
"""x
y"""
'\n\t\\\'\"\a\b\f\v\r\0\x41\101\u00e9\U0001f600'
'\q'
'a\
b'
r'\n\''
R"\d+"
u'x'
b'abc\x00\xff\n'
rb'\x00'
Rb'\d'
bR'\d'
'a' 'b' "c"
b'a' b'b'
'\x7f\x80\xa0\xad'
'\u200b\u3000\ue000\U000e0001'
'é日本😀'
'\ud800'
True
False
None
...
Ellipsis
NotImplemented
()
(1,)
1,
1, 2
(1, 2)
[]
[1,]
[1, 'a', None, 1.5, True, b'x']
{}
{'a': 1, 'b': [1, 2], 3: 'c', None: 4, (1, 2): 5, 1.5: 6}
{1: 'a', True: 'b', 1.0: 'c'}
{'a': 1, **{'b': 2, 'a': 3}, 'c': 4}
{1}
{1, 1, True, 1.0}
{*()}
{*[1], *(1,)}
[*l, *t, *"ab"]
(*l, 0)
[*{'a': 1, 'b': 2}]
__debug__
# names and lookups
a
d
date
foo
print
len
str
int.param
datetime
timedelta
d['id']
d['nested']['k'][1]['x']
d['foo']
d[1]
d[[]]
l[0]
l[-1]
l[3]
l[-4]
l[True]
l['a']
l[1.0]
t[0]
t[5]
s[0]
s[-1]
s[99]
s['a']
u[1]
u[-3:]
by[0]
by[1:3]
by[9]
by['a']
a[0]
n['x']
len[0]
s[1:5]
s[::-1]
s[::2]
s[-5:]
s[:-6]
s[5:2]
s[100:]
s[-100:3]
s[8:2:-2]
s[::0]
s['a':]
u[::-1]
u[2:7:2]
l[1:]
l[::-1]
l[:]
t[1:]
t[::-1]
l[None:None:None]
l[big:]
l[:big]
range(10)[2:8:3]
range(10)[-1]
range(10)[10]
range(10)[::-1]
"abc"[slice(1, None)]
[1,2,3,4,5,6][5:0:-2]
{'a': 1}[1:2]
# arithmetic
1 + 2 * 3
a + b * c
a - b - c
a / b
a // b
c // b
c % b
a % c
c % a
-a // b
divmod(c, b)
divmod(a, c)
divmod(-7.5, 2)
divmod(7, -2.5)
7.5 // 2
-7.5 // 2
7.5 % -2
-7.5 % 2
1e300 % 7
5.0 // 0.1
-0.0
0.0 * -1
1 / 3
10 / 2
2 ** 10
2 ** 100
2 ** -1
(-2) ** 3
(-2) ** -3
-2 ** 2
2 ** 3 ** 2
2 ** 0.5
4 ** 0.5
(-8) ** 2.0
(-8) ** (1/3)
0 ** 0
0.0 ** 0
0 ** -1
0.0 ** -1
10.0 ** 400
1 / 0
1 // 0
1 % 0
1.0 / 0
1.0 // 0
1.0 % 0
divmod(1, 0)
divmod(1.0, 0)
big + 1
big * big
big - big
-big
big // 7
big % 7
-big // 7
-big % 7
big % -7
big / 3
big ** 2
big ** 3 % 1000007
2 ** 200 // 3 ** 50
9223372036854775807 + 1
-9223372036854775808 - 1
9223372036854775807 * 2
-9223372036854775808 // -1
-9223372036854775808 % -1
4294967296 * 4294967296
3037000500 * 3037000500
big + 1.5
big * 0.0
1 << 3
1 << 64
1 << 100 >> 98
-1 >> 3
-8 >> 1
big >> 40
-big >> 40
1 << -1
1 >> -1
5 & 3
5 | 3
5 ^ 3
~5
~-1
-5 & 3
-5 | 3
-5 ^ 3
big & 0xffff
big | 1
-big & 0xffff
-big | 0xff
big ^ -1
~big
True & False
True | False
True ^ True
True + True
True * 3
-True
+True
~True
not True
True & 1
1.5 & 1
1.5 << 1
~1.5
1 @ 2
+a
-f
+f
- - a
0.1 + 0.2
1e308 * 10
-1e308 * 10
1e16 + 1
100 * 1.1
3 * 0.1
2.5 * 2
1e22
1e21
1.0
100.0
12345678901234567890.0
int(1e22)
int(1e18)
int(-1.9)
int(1e400)
float(big)
float(10 ** 400)
10 ** 400 / 10 ** 399
10 ** 400 / 1.5
1 / 10 ** 400
# strings and sequences
"a" + "b"
"a" * 3
3 * "ab"
"a" * -1
"a" * 0
"a" * True
"" * big
"a" * big
[1] * 2
2 * [1, 2]
(1, 2) * 2
[1] + [2]
(1,) + (2, 3)
b"a" + b"b"
b"ab" * 2
"a" + 1
1 + "a"
"a" - "b"
"a" * "b"
"a" * 1.5
[1] + (1,)
(1,) + [1]
{} + {}
None + 1
b"a" + "a"
"a" + b"a"
[] - []
{'a': 1} | {'b': 2, 'a': 3}
{'a': 1} & {'b': 2}
-"a"
+[]
~"a"
{1, 2} - {2}
{1} & {1, 2}
{2} | {2}
{1, 2} ^ {2, 1, 3}
{1} - [1]
d.keys() & {"id"}
{'a': 1}.keys() | {'a'}
{'a': 1}.keys() - {'a'}
{'a': 1}.items() & {('a', 1)}
frozenset([1]) | {1}
{1} | frozenset([1])
# comparison
1 < 2
1 < 2 < 3
1 < 3 < 2
3 > 2 > 1
1 == 1.0
1 == True
1 is 1
None is None
n is None
n is not None
a is not None
[] is []
l is l
l == [3, 1, 2]
1 != 2
"a" < "b"
"a" < "B"
"abc" < "abd"
"" < "a"
"é" > "z"
[1, 2] < [1, 3]
[1, 2] < [1, 2, 3]
[1, 2] <= [1, 2]
[2] > [1, 9]
(1, 'a') < (1, 'b')
(1, 2) == [1, 2]
[1, 'a'] < [1, 2]
[1, 'a'] < [2, 2]
[] < ()
1 < "a"
"a" >= 1
None < None
None < 1
{} < {}
{'a': 1} == {'a': 1.0}
{'a': 1, 'b': 2} == {'b': 2, 'a': 1}
{'a': 1} == {'a': 2}
{1} < {1, 2}
{1, 2} <= {1, 2}
{1, 2} > {1}
{1} >= {2}
{1, 2} == {2, 1}
{1} == frozenset([1])
{1} < [1, 2]
1.5 < 2
big > 1e29
big == float(big)
2 ** 53 == 2.0 ** 53
2 ** 53 + 1 == 2.0 ** 53
9007199254740993 > 9007199254740992.0
1 == "1"
None == 0
"a" == b"a"
b"a" < b"b"
b"a" < "a"
float("nan") == float("nan")
float("nan") < 1
float("nan") != 1
1 < float("inf")
range(3) == range(0, 3, 1)
range(0) == range(5, 1)
range(3) == [0, 1, 2]
1 < 2 == True
1 in [1] == True
(1, 2, 3) > (1, 2)
True < 2
abs == abs
str == str
str is str
type(1) == int
type(1) is int
type("a") in (str, bytes)
# membership
"a" in "abc"
"" in "abc"
"cat" in tags
"cat" not in tags
"girl" in tags
extension in ("jpg", "png")
extension in {"jpg", "png"}
extension not in ["gif"]
extension in "jpg,png"
1 in {1: 2}
1.0 in {1: 2}
"id" in d
12345 in d.values()
("id", 12345) in d.items()
[] in [[]]
[] in {1: 2}
[] in {1}
None in t
1 in t
1 in 1
1 in "a"
"a" in 1
"a" in None
1 in range(5)
5 in range(5)
2.0 in range(5)
2.5 in range(5)
"a" in range(5)
3 in range(0, 10, 2)
97 in b"abc"
b"bc" in b"abc"
"a" in b"abc"
300 in b"abc"
3 in iter([1, 2, 3])
3 in (x for x in [1, 2])
{1} in [{1}]
{1} in {frozenset([1])}
1 not in 1
# boolean and conditional
a and b
z and foo
z or b
a or foo
not a
not z
not not a
not ""
not a == 5
z or e or n
a and e and foo
a if yes else foo
foo if no else b
a if z else b if z else c
yes and no or yes
1 if [] else 2
1 if [0] else 2
[] or {} or () or 0 or 0.0 or None or ""
not (1 and 0)
# lambda and calls
(lambda: 1)()
(lambda x: x * 2)(4)
(lambda x, y=2: x + y)(1)
(lambda x, y=2: x + y)(1, y=5)
(lambda *a: a)(1, 2, 3)
(lambda **k: k)(x=1, y=2)
(lambda a, *b, c=3, **d: (a, b, c, d))(1, 2, 3, c=4, e=5)
(lambda a, /, b, *, c: (a, b, c))(1, b=2, c=3)
(lambda x: lambda y: x + y)(1)(2)
(lambda x, y: 1)(1)
(lambda x, y=1: 1)(1, 2, 3)
(lambda: 1)(1)
(lambda x: 1)(1, 2)
(lambda x, /: 1)(x=1)
(lambda *, x: 1)()
(lambda x: 1)(1, x=2)
(lambda x, y, z: 1)()
(lambda x: 1)(y=1)
(lambda f: f(f, 10))(lambda f, n: 1 if n < 2 else n * f(f, n - 1))
(lambda f: f(f))(lambda f: f(f))
(lambda x: (y := x + 1, y * 2))(3)
(lambda *a, **k: (a, k))(*[1, 2], *(3,), k=1, **{'z': 2})
max(*l)
max(*l, 9)
dict(a=1, **{'b': 2})
dict(**{'a': 1}, **{'a': 2})
dict(a=1, **{'a': 2})
dict(**{1: 2})
max(*1)
max(**1)
(1)()
"a"()
None()
[*1]
(*1,)
{*1}
{**1}
{**{'a': 1}, **None}
# comprehensions
[x for x in l]
[x * 2 for x in l if x > 1]
[(x, y) for x in range(3) for y in range(x)]
[x for x in range(20) if x % 2 if x % 3]
[[y for y in range(x)] for x in range(3)]
[x + y for x, y in [(1, 2), (3, 4)]]
[x for x, in [(1,), (2,)]]
[(x, y) for x, *y in ["abc", "d"]]
[(x, y, w) for (x, y), w in [((1, 2), 3)]]
[a for a in range(3)]
{x for x in [1, 1]}
{x: x ** 2 for x in range(4)}
{k: v for k, v in d["nested"].items()}
{v: k for k, v in {'a': 1, 'b': 2}.items() if v > 1}
(x for x in l)
list(x for x in l)
sum(x for x in range(10))
sum(x * y for x in range(4) for y in range(4) if x != y)
any(t in ("cat", "bird") for t in tags)
all(len(t) > 3 for t in tags)
any("girl" in t for t in tags)
", ".join(t.upper() for t in tags)
", ".join(sorted(tags))
next(x for x in l if x > 1)
next((x for x in l if x > 5), None)
next(x for x in l if x > 5)
[x for x in 5]
(x for x in 5)
[x for x, y in [1]]
[a for a, b in [(1, 2, 3)]]
[a for a, b in [(1,)]]
[a for a, *b in [()]]
[y for x in l if (y := x * 2) > 2]
[lambda: x for x in range(3)][0]()
[f(1) for f in [lambda x: x + 1, str]]
[x for x in (y for y in l)]
[*(x for x in l)]
list(next(iter([])) for x in l)
[i for i in range(5) if i in l]
(y := 5) + y
[y := 1, y ** 2]
(y := [1, 2, 3])[0] + len(y)
# f-strings
f""
f"abc"
f"{a}"
f"{a}{b}"
f"{{}}"
f"{{{a}}}"
f"{s!r}"
f"{u!a}"
f"{a!s}"
f"{a:5}|"
f"{s:>20}"
f"{s!r:>20}"
f"{f:.3f}"
f"{a:{b}}"
f"{f:{a}.{b}f}"
f"{f:0{a + 5}.{b}f}"
f"{a=}"
f"{a = }"
f"{a=!s}"
f"{f=:.3f}"
f"{a + b = }"
f"{s=}"
f"{date:%Y-%m-%d}"
f"{date:%H:%M}"
f"{date}"
f"{d['id']}"
f"{d['nested']['k'][1]['x']:>3}"
f"{'a' if a else 'b'}"
f"{a:>{b * 5}}"
f"{(lambda x: x * 2)(3)}"
f"{ {'a': 1}['a'] }"
f"{[x for x in l]}"
f"{l!r:>12}"
f'{"a" "b"}'
f"a" "b{c}" f"{c}"
rf"\d{a}"
fr"\{a}"
f"\x41{a}\n"
f"{a,}"
f"{a, b}"
f"""{
a
}"""
f"""{s.replace("l", "'")}"""
f"{n}"
f"{n:5}"
f"{l:5}"
f"{a:d}{a:x}{a:b}"
f"{a:s}"
f"{yes:5}"
f"{yes}"
f"{'{'}"
f"{a!r:^{10}}"
f"{a:{'>'}{10}}"
f"{3.14159:.2f} {1000000:,}"
f"{a:=+5}"
f"{a!r}" 'x' f"{b}"
f"{foo}"
f"{a:%}"
f"{date.year}{date.month:02}{date.day:02}"
f"{*l,}"
f"{a:}"
# str methods
"hELLO wORLD".capitalize()
"ß".upper()
"ßTRASSE".casefold()
"ǆ".title()
"ŉ".upper()
"İ".lower()
"ΑΣ".lower()
"Σ".lower()
u.upper()
u.lower()
u.title()
u.swapcase()
"they're bill's friends".title()
"hello world".title()
"ab1cd".title()
"x".center(5, "*")
"xy".center(5)
"xy".center(6)
"x".center(4)
"abc".center(2)
"x".center("a")
"x".center(5, "ab")
"x".center(5, 1)
"abcabc".count("bc")
"aaaa".count("aa")
"abc".count("")
"abcabc".count("b", 2)
"abcabc".count("b", 2, 4)
"héllo".encode()
"héllo".encode("latin-1")
"héllo".encode("ascii")
"héé".encode("ascii", "strict")
"héllo".encode("ascii", "ignore")
"héllo".encode("ascii", "replace")
"héllo".encode("ascii", "xmlcharrefreplace")
"héllo".encode("ascii", "backslashreplace")
"h€".encode("latin-1")
"h€".encode("cp1252")
"日".encode("cp1252")
"a".encode("utf-16")
"a😀".encode("utf-16-le")
"a".encode("utf-32-be")
"a".encode("utf-8-sig")
"\udc80".encode()
"\udc80".encode("utf-8", "surrogateescape")
"a".encode("foo")
"a".encode(errors="foo")
"é".encode("ascii", "foo")
"file.jpg".endswith(".jpg")
"file.jpg".endswith((".png", ".jpg"))
"file.jpg".startswith("ile", 1)
"file.jpg".startswith("fi", 0, 1)
"file.jpg".startswith("")
"abc".startswith("", 4)
"abc".startswith(1)
"abc".startswith(("a", 1))
"abc".startswith((1, "a"))
"a\tb\tcd\te".expandtabs()
"a\tb".expandtabs(4)
"a\tb".expandtabs(0)
"abcabc".find("c")
"abcabc".find("x")
"abcabc".find("c", 3)
"abcabc".find("a", 1, 3)
"abcabc".find("")
"abc".find("", 5)
"abcabc".rfind("a")
"abcabc".rfind("")
"éaéa".find("a", 2)
"abc".find(1)
"abc".index("c")
"abc".index("x")
"abcabc".rindex("b")
"abc".rindex("x")
"abc1".isalnum()
"".isalnum()
"abcé".isalpha()
"ab1".isalpha()
"abc".isascii()
"é".isascii()
"".isascii()
"١٢".isdecimal()
"²".isdigit()
"²".isdecimal()
"½".isnumeric()
"½".isdigit()
"123".isdigit()
"-1".isdigit()
"abc_1".isidentifier()
"1abc".isidentifier()
"é1".isidentifier()
"class".isidentifier()
"abc".islower()
"aBc".islower()
"123".islower()
"a1".islower()
"ABC".isupper()
"ABc".isupper()
"a b".isprintable()
"a\n".isprintable()
"".isprintable()
" \t\n".isspace()
"\u3000".isspace()
"".isspace()
"Hello World".istitle()
"Hello world".istitle()
"HELLO".istitle()
",".join(["a", "b"])
",".join("abc")
",".join([])
",".join({"a": 1, "b": 2})
",".join([1])
",".join(["a", None])
",".join(1)
"x".ljust(3) + "|"
"x".ljust(3, "-")
"x".rjust(3)
"x".rjust(3, "é")
"  a b ".strip()
"  a b ".lstrip()
"  a b ".rstrip()
"xxaxx".strip("x")
"xyaxy".lstrip("yx")
"xyaxy".rstrip("yx")
"\u3000a\u2003".strip()
"abc".strip("")
"abc".strip(None)
"abc".strip(1)
"éaé".strip("é")
"a.b.c".partition(".")
"a.b.c".rpartition(".")
"abc".partition(".")
"abc".rpartition(".")
"abc".partition("")
"abc".partition(1)
"prefix-a".removeprefix("prefix-")
"prefix-a".removeprefix("x")
"a.jpg".removesuffix(".jpg")
"a.jpg".removesuffix("")
"abc".removeprefix(1)
"aaa".replace("a", "b")
"aaa".replace("a", "b", 2)
"aaa".replace("a", "b", 0)
"aaa".replace("a", "b", -1)
"abc".replace("", "-")
"abc".replace("", "-", 2)
"éa".replace("", "-")
"abc".replace("b", "")
"abc".replace("a")
"abc".replace("a", 1)
"abc".replace(1, "a")
"a b  c".split()
" a b ".split()
" a b c ".split(None, 1)
" a b c ".rsplit(None, 1)
"a,b,,c".split(",")
"a,b,,c".split(",", 1)
"a,b,,c".rsplit(",", 1)
"a,b,,c".rsplit(",", 9)
"a--b--c".split("--")
"".split()
"".split(",")
"a b".split("")
"a b".split(1)
"a b".split(maxsplit=1)
"a,b".split(sep=",")
"a b".split(",", 1, 2)
"a b".split(x=1)
"a\nb\r\nc\rd".splitlines()
"a\nb\r\nc\rd".splitlines(True)
"a\x0bb\x0cc\x1cd\x85e\u2028f".splitlines()
"a\n\nb\n".splitlines()
"a\n\nb\n".splitlines(keepends=True)
"".splitlines()
"aBc".swapcase()
"abc".translate({97: "x", 98: None, 99: 100})
"abc".translate(str.maketrans("ab", "xy", "c"))
"abc".translate(str.maketrans({"a": "1", 98: "2"}))
str.maketrans("ab", "x")
"abc".translate({97: 1.5})
"aBc".upper()
"aBc".lower()
"abc".upper(1)
"42".zfill(5)
"-42".zfill(5)
"+42".zfill(2)
"".zfill(2)
"abc".foo
"abc".foo()
# str.format
"{}".format(1)
"{} {}".format(1, 2)
"{0} {1} {0}".format("a", "b")
"{a} {b}".format(a=1, b=2)
"{:>5}|{:<5}|{:^5}".format(1, 2, 3)
"{0:.2f}".format(3.14159)
"{0[a]}".format({"a": 1})
"{0[0]}".format([1])
"{0.year}".format(date)
"{0:%Y/%m}".format(date)
"{!r} {!s} {!a}".format("é", "é", "é")
"{:{}}".format("a", 5)
"{:{w}.{p}f}".format(3.14159, w=8, p=2)
"{{}}".format()
"{}".format()
"{a}".format()
"{0} {}".format(1)
"{} {0}".format(1)
"{".format()
"}".format()
"{!x}".format(1)
"{!}".format(1)
"{a.b}".format(a=1)
"{a[b]}".format(a={})
"{a[0]}".format(a=[])
"{a".format(a=1)
"{:d}".format("a")
"{a[b}".format(a=1)
"{a[]}".format(a=1)
"{a.}".format(a=1)
"{0[a][0]}".format({"a": [5]})
"{a}".format_map({"a": 1})
"{b}".format_map({"a": 1})
"{:,}".format(1234567)
"{0!r:>10}".format("a")
"{d[nested][k][0]}".format(d=d)
"{1}".format(1)
# percent formatting
"%s" % "a"
"%s %s" % ("a", 1)
"%d" % 3.7
"%d" % True
"%i" % -5
"%5d|" % 42
"%-5d|" % 42
"%05d" % 42
"%+d" % 42
"% d" % 42
"%x" % 255
"%#x" % 255
"%X" % 255
"%#X" % 255
"%o" % 8
"%#o" % 8
"%x" % -255
"%08x" % 255
"%#08x" % 255
"%.3d" % 5
"%f" % 1.5
"%.2f" % 1.005
"%.0f" % 0.5
"%.0f" % 1.5
"%e" % 12345.678
"%E" % 12345.678
"%g" % 12345.678
"%g" % 1e10
"%G" % 1e-10
"%.3g" % 0.00012345
"%#g" % 1.0
"%10.3f|" % 3.14159
"%-10.3f|" % 3.14159
"%010.3f|" % -3.14159
"%f" % float("inf")
"%5.1f" % float("nan")
"%c" % "x"
"%c" % 97
"%c" % 0x1f600
"%r" % "a"
"%a" % "é"
"%.2s" % "abc"
"%5.2s|" % "abc"
"%-5s|" % "ab"
"%%" % ()
"100%%" % ()
"%(a)s %(b)d" % {"a": 1, "b": 2}
"%(a)s" % {"b": 1}
"%(a)05.1f" % {"a": 2.25}
"%*d" % (5, 42)
"%-*d|" % (5, 42)
"%.*f" % (2, 3.14159)
"%s" % (1, 2)
"%s" % ((1, 2),)
"%s" % [1, 2]
"%s" % None
"%d" % "a"
"%d" % ()
"%d" % (1, 2)
"%d" % None
"%x" % 1.5
"%f" % "a"
"%c" % "ab"
"%c" % 1.5
"%c" % -1
"%y" % 1
"%" % 1
"%(a)s" % 1
"%(a" % {"a": 1}
"abc" % 1
"abc" % ()
"abc" % {"a": 1}
"%d" % big
"%x" % big
"%ld" % 1
b"%s %d" % (b"a", 1)
b"%s" % "a"
b"%b" % b"x"
b"%a" % "é"
# bytes
by
len(by)
list(by)
b"abc".decode()
b"\xc3\xa9".decode()
b"\xff".decode()
b"a\xffb".decode("utf-8", "replace")
b"a\xffb".decode("utf-8", "ignore")
b"a\xffb".decode("utf-8", "backslashreplace")
b"\xff".decode("utf-8", "surrogateescape")
b"\xe2\x82".decode()
b"\xe2\x82a".decode()
b"\xe2\x82a".decode(errors="replace")
b"\xe9".decode("latin-1")
b"\xe9".decode("ascii")
b"\x80".decode("cp1252")
b"\x81".decode("cp1252")
b"\xff\xfea\x00".decode("utf-16")
b"a\x00".decode("utf-16-le")
b"a".decode("utf-16-le")
b"\x00a".decode("utf-16-be")
b"abc".hex()
b"abc".hex("-")
b"abcde".hex(":", 2)
b"abcde".hex(":", -2)
bytes.fromhex("61 62")
bytes.fromhex("6")
bytes.fromhex("zz")
b"a,b".split(b",")
b" a b ".split()
b"abc".upper()
b"ABC".lower()
b"hello world".title()
b"abc".replace(b"b", b"x")
b"abc".startswith(b"a")
b"abc".startswith("a")
b"abc".find(b"c")
b"abc".find(99)
b"abc".index(b"x")
b"a-b".partition(b"-")
b",".join([b"a", b"b"])
b",".join(["a"])
b" a ".strip()
b"abc".count(b"b")
b"5".zfill(3)
b"abc".isalpha()
b"123".isdigit()
b"a\nb".splitlines()
b"abc".foo
bytes()
bytes(3)
bytes([1, 2, 255])
bytes("é", "utf-8")
bytes("é", "ascii")
bytes("a")
bytes([256])
bytes(-1)
bytes(b"ab")
bytes(1.5)
str(b"ab")
str(b"ab", "utf-8")
str(b"\xff", "utf-8")
str(1, "utf-8")
str("a", "utf-8")
# lists and tuples
l.index(1)
l.index(9)
l.index(3, 1)
l.count(1)
[1, 1.0, True].count(1)
l.copy()
l.sort()
l.append(5)
l.pop()
[1, 2].pop(0)
[].pop()
[1].pop(5)
[1].pop("a")
[1].remove(2)
[1].remove(1)
[1].append(1, 2)
[1].append()
[1].insert(1)
[1].extend(5)
[1].foo
(x := [3, 1, 2], x.sort(), x)[2]
(x := [3, 1, 2], x.sort(reverse=True), x)[2]
(x := ["b", "A", "c"], x.sort(key=str.lower), x)[2]
(x := [1], x.append(2), x)[2]
(x := [1], x.extend("ab"), x)[2]
(x := [1], x.insert(0, 5), x)[2]
(x := [1, 2, 3], x.insert(-1, 5), x)[2]
(x := [1, 2, 3], x.reverse(), x)[2]
(x := [1, 2, 3], x.remove(2), x)[2]
(x := [1, 2, 3], x.pop(1), x)
(x := [1, 2, 3], x.clear(), x)[2]
t.index(1)
t.index(9)
t.count(None)
t.append
(1, 2).__len__()
sorted(l)
sorted(l, reverse=True)
sorted("hello")
sorted({"b": 1, "a": 2})
sorted(["b", "A", "c"], key=str.lower)
sorted(["bb", "a", "ccc"], key=len, reverse=True)
sorted([(1, "b"), (1, "a"), (0, "c")])
sorted([(1, "b"), (1, "a"), (0, "c")], key=lambda x: x[0])
sorted([(1, "b"), (1, "a"), (0, "c")], key=lambda x: x[0], reverse=True)
sorted([1, "a"])
sorted(["a", 1])
sorted([3, 2, "a", 1])
sorted([None, 1])
sorted([5, 3.5, True, 2])
sorted(1)
sorted([1], 1)
sorted([(i * 7919) % 101 for i in range(100)]) == sorted(set((i * 7919) % 101 for i in range(100)))
sorted([-x for x in range(100)])[:5]
[x[0] for x in sorted(enumerate([(i * 31) % 7 for i in range(150)]), key=lambda x: x[1])][:30]
# dicts
d.get("id")
d.get("foo")
d.get("foo", 1)
d.get([])
d.keys()
{'a': 1}.values()
{'a': 1}.items()
list(d)
len(d)
list({'a': 1}.items())
{'a': 1}.pop("a")
{'a': 1}.pop("b")
{'a': 1}.pop("b", 5)
{}.popitem()
{'a': 1, 'b': 2}.popitem()
(x := {'a': 1}, x.setdefault("a", 2), x.setdefault("b", 3), x)
(x := {'a': 1}, x.update({"b": 2}), x)[2]
(x := {'a': 1}, x.update([("b", 2)]), x)[2]
(x := {'a': 1}, x.update(b=2, a=3), x)[2]
(x := {'a': 1}, x.clear(), x)[2]
{'a': 1}.copy()
dict.fromkeys("ab")
dict.fromkeys("ab", 1)
dict()
dict([("a", 1), ("b", 2)])
dict([["a", 1]], b=2)
dict({"a": 1}, a=2)
dict(zip("ab", (1, 2)))
dict(["ab"])
dict(1)
dict([1])
dict([(1, 2, 3)])
dict(a=1)["a"]
{'a': 1}.foo
{1: 2}[3]
{1: 2}["a"]
{(1, 2): 3}[1, 2]
{None: 1}[None]
{1.0: 'a'}[1]
{[1]: 2}
{{}: 1}
list({'a': 1, 'b': 2}.keys())[::-1]
{'a': 1}.keys() == {'a': 2}.keys()
{'a': {'b': 1}}['a']['b']
len({'a': 1}.items())
1 in {'a': 1}.values()
# sets
len({1, 2, 3})
{1}.union({1}, [1])
{1, 2}.intersection([2, 3])
{1, 2}.difference([2])
{1, 2}.symmetric_difference([2])
{1}.issubset([1, 2])
{1, 2}.issuperset([1])
{1}.isdisjoint([2])
{1}.isdisjoint([1])
{1}.remove(2)
set().pop()
{1}.pop()
(x := {1}, x.add(1), x.discard(2), x)[3]
(x := {1, 2}, x.remove(1), x)[2]
(x := {1}, x.update([1]), x)[2]
(x := {1, 2}, x.difference_update([1]), x)[2]
(x := {1, 2}, x.intersection_update([1]), x)[2]
{1}.add([])
{[]}
set("a")
set()
frozenset()
frozenset([1])
set(1)
{1}.foo
sorted({3, 1, 2})
sorted(set(tags) & {"cat", "dog"})
set(tags) & {"cat", "dog"}
bool({1} & {2})
{1}[0]
hash(frozenset([1])) == hash(frozenset([1]))
# numbers
(5).bit_length()
(0).bit_length()
(-255).bit_length()
big.bit_length()
(255).bit_count()
(1024).to_bytes(2, "big")
(1024).to_bytes(4, "little")
(-1).to_bytes(2, "big", signed=True)
(-1).to_bytes(2, "big")
(256).to_bytes(1, "big")
(1).to_bytes(1, "foo")
big.to_bytes(16, "big")
int.from_bytes(b"\x01\x00", "big")
int.from_bytes(b"\xff\xff", "big", signed=True)
int.from_bytes(b"\x01\x02", "little")
(5).as_integer_ratio()
(5).real
(5).imag
(5).numerator
(5).denominator
(5).foo
(1.5).is_integer()
(2.0).is_integer()
(1.5).as_integer_ratio()
(0.1).as_integer_ratio()
(-0.75).as_integer_ratio()
(1.5).hex()
(-0.1).hex()
(0.0).hex()
float.fromhex("0x1.8p+0")
float.fromhex("-0x1p-2")
(1.5).real
(1.5).foo
(1+2j).real
(1+2j).imag
(1+2j).conjugate()
(1+2j) * (3-1j)
(1+2j) / (3-1j)
(1+2j) == (1+2j)
1j ** 2
1 + 0j == 1
1j < 2
-1j
complex(1, 2)
abs(3+4j)
# builtins
abs(-5)
abs(-5.5)
abs(-big)
abs(True)
abs("a")
abs()
abs(1, 2)
all([])
all([1, 0])
any([])
any([0, 1])
any(1)
ascii("é日😀\n")
bin(10)
bin(-10)
oct(64)
hex(255)
hex(-255)
hex(big)
hex(1.5)
bin("a")
bool()
bool([])
bool("0")
bool(1, 2)
callable(len)
callable(1)
callable(str)
callable(lambda: 1)
chr(97)
chr(0x1f600)
chr(-1)
chr("a")
chr(0x110000)
ord("a")
ord("é")
ord("ab")
ord(1)
ord(b"a")
enumerate([1])
list(enumerate("ab"))
list(enumerate("ab", 1))
list(enumerate("ab", start=5))
enumerate(1)
filter(None, [0, 1, "", "a"])
list(filter(None, [0, 1, "", "a"]))
list(filter(lambda x: x > 1, l))
filter(None)
list(filter(1, [1]))
map(str, l)
list(map(str, l))
list(map(lambda x, y: x + y, [1, 2, 3], [4, 5]))
map(1)
map(len, 1)
list(map(1, [1]))
list(map(len, [1]))
float("1.5")
float(" 1_0.5 ")
float("1e3")
float("inf")
float("-Infinity")
float("nan")
float("a")
float("")
float([])
float()
float(1)
float("1_")
float("١")
format(1, "05")
format("a")
format(1, 2)
getattr(d, "keys")()
getattr("a", "upper")()
getattr(1, "foo")
getattr(1, "foo", None)
getattr(1, 2)
hasattr(1, "real")
hasattr(1, "foo")
hasattr(d, "get")
hasattr(1, 2)
hash(1)
hash(-1)
hash(1.5)
hash(1.0)
hash(2 ** 61)
hash(-2 ** 61 - 5)
hash(0.1)
hash(-2.75)
hash(1e300)
hash(float("inf"))
hash(True)
hash([])
hash("a") == hash("a")
hash((1, 2)) == hash((1, 2))
id(l) == id(l)
int()
int("5")
int(" -5 ")
int("1_000")
int("1__0")
int("_1")
int("5.5")
int("")
int("a")
int(5.9)
int("ff", 16)
int("0xff", 16)
int("0xff", 0)
int("0b11", 0)
int("017", 0)
int("0", 0)
int("z", 36)
int("9", 8)
int("a", 1)
int("a", base=16)
int(1, 2)
int([])
int(None)
int(b"12")
int("١٢")
int(float("nan"))
int("1" * 30)
int("-" + "f" * 20, 16)
isinstance(1, int)
isinstance(True, int)
isinstance(1, (str, int))
isinstance(1, str)
isinstance("a", str)
isinstance(1.0, float)
isinstance(l, list)
isinstance(d, dict)
isinstance(t, tuple)
isinstance({1}, set)
isinstance(date, datetime)
isinstance(delta, timedelta)
isinstance(None, type(None))
isinstance(KeyError(), LookupError)
isinstance(KeyError(), ValueError)
isinstance(1, object)
isinstance(int, type)
isinstance(1, 1)
isinstance(1)
issubclass(bool, int)
issubclass(KeyError, Exception)
issubclass(int, str)
issubclass(FileNotFoundError, OSError)
issubclass(1, int)
iter([1])
iter(1)
list(iter([1, 2]))
list(iter((x := [3, 2, 1]).pop, 1))
next(iter([1]))
next(iter([]))
next(iter([]), 5)
next(1)
len("abc")
len("é日😀")
len(range(10))
len(range(0, 10, 3))
len(1)
len(None)
len()
len(1, 2)
len(x=1)
len(iter([]))
list()
list("abc")
list(range(5))
list({'a': 1})
list(1)
list(1, 2)
tuple()
tuple([1, 2])
tuple("ab")
tuple(1)
max(l)
max(1, 2)
max("abc")
max(["a", "bbb", "cc"], key=len)
max([], default=5)
max([])
max()
max(1)
max(1, "a")
max(1, 2, default=3)
max(1, 2, foo=3)
min(l)
min("b", "a")
min(1, "a")
min([3, 1, 2], key=lambda x: -x)
min([], default=None)
max(1, 1.0)
max(1.0, 1)
pow(2, 10)
pow(2, 10, 1000)
pow(3, -1, 7)
pow(2, -1, 4)
pow(2, 3, 0)
pow(2, 0.5)
pow(2, 3, -5)
pow(-3, 3, 5)
pow(big, 5, 97)
pow(2, 3, 1.5)
pow("a", 2)
range(5)
range(1, 5)
range(1, 5, 2)
list(range(5, 0, -2))
list(range(5, 1))
range()
range("a")
range(1.0)
range(1, 2, 0)
range(3).start
range(1, 9, 2).stop
range(1, 9, 2).index(3)
range(5).count(2)
repr("a")
repr(1.0)
repr([1, "a"])
reversed(l)
list(reversed(l))
list(reversed("abc"))
list(reversed(range(5)))
list(reversed({'a': 1, 'b': 2}))
"".join(reversed("abc"))
reversed(1)
reversed({1})
round(2.5)
round(3.5)
round(-2.5)
round(2.675, 2)
round(2.5, 0)
round(1234.5678, -2)
round(5)
round(1250, -2)
round(1350, -2)
round(-1250, -2)
round(1.005, 2)
round(0.5)
round(1e20)
round(1.5, "a")
round("a")
round(None)
round(float("nan"))
round(float("inf"))
round(1e300, 5)
round(1.123456789, 5)
round(big, -20)
round(number=1.55, ndigits=1)
slice(1, 2)
slice(1)
slice(1, 10, 2).indices(5)
str()
str(1)
str(1.0)
str(None)
str([1, "a"])
str((1,))
str(1, 2)
sum(l)
sum([0.1] * 10)
sum([[1], [2]], [])
sum(l, 10)
sum([], 5)
sum(["a"])
sum("a", "")
sum(1)
sum([1.5, 2])
sum([True, True])
type(1)
type("a")
type(None)
type(l)
type(date)
type(delta)
type(len)
type(lambda: 1)
type(str)
type(1).__name__
type(l).__name__
str.__name__
(1).__class__
(1).__class__.__name__
zip([1, 2], "ab")
list(zip([1, 2], "ab"))
list(zip([1, 2], "abc", (3, 4)))
list(zip())
list(zip([1, 2], "abc", strict=True))
list(zip([1, 2, 3], "ab", strict=True))
zip(1)
zip([1], 1)
object() == object()
type(object())
KeyError("a")
str(KeyError("a"))
ValueError("a", 1)
str(ValueError("a", 1))
str(ValueError())
ValueError("x").args
ValueError
KeyError.__name__
OSError is IOError
str.upper("a")
str.upper(1)
str.upper()
str.join(",", "ab")
dict.get({"a": 1}, "a")
list(map(str.strip, [" a ", "b "]))
list(map(int, "123"))
any(map(tags.__contains__, ("cat", "x")))
list(map("{}-{}".format, "ab", "cd"))
tags.__len__()
"a".__add__("b")
(5).__mod__(3)
"a".__eq__("a")
__import__("math").pi
__import__("foo_bar")
(lambda x: 1).__name__
print("", end="")
# dates
date
date.year
date.month, date.day, date.hour, date.minute, date.second, date.microsecond
date.tzinfo
str(date)
date.isoformat()
date.isoformat(" ")
date.isoformat(sep="_", timespec="minutes")
date.isoformat(timespec="milliseconds")
date.isoformat(timespec="foo")
date.strftime("%Y-%m-%d %H:%M:%S")
date.strftime("%a %A %b %B %d %e %I %p %j %U %W %w %y %C %G %V %u %% %f")
date.strftime("%D %F %T %R %c %x %X %n%t|")
date.strftime(1)
date.strftime()
date.weekday()
date.isoweekday()
date.isocalendar()
date.isocalendar()[1]
date.isocalendar().week
date.toordinal()
date.timestamp()
date.date()
date.time()
str(date.date())
str(date.time())
date.replace(year=2020)
date.replace(2020, 2, 29)
date.replace(month=13)
date.replace(day=31, month=2)
date.replace(hour=25)
date.ctime()
date.timetuple()
date.timetuple().tm_year
date.utcoffset()
date.foo
date > datetime(2009, 1, 1)
date >= datetime(2010, 1, 2, 3, 4, 5)
date == datetime(2010, 1, 2, 3, 4, 5)
date < datetime(2009, 1, 1)
date < 5
date == 5
date - datetime(2010, 1, 1)
date + timedelta(1)
timedelta(1) + date
date - timedelta(days=1, hours=5)
date + 1
date - 1
date + date
date - date
datetime(2020, 1, 1)
datetime(2020, 1, 1, 5, 6, 7, 8)
datetime(2020, 13, 1)
datetime(2020, 2, 30)
datetime(0, 1, 1)
datetime(2020, 1)
datetime(2020, 1, 1, 24)
datetime(2020, 1, 1, 1, 60)
datetime(2020, 1, 1, microsecond=1000000)
datetime("a", 1, 1)
datetime(year=2020, month=5, day=6)
datetime.strptime("2020-01-02", "%Y-%m-%d")
datetime.strptime("2020-01-02 10:11", "%Y-%m-%d")
datetime.strptime("x", "%Y")
datetime.fromtimestamp(0)
datetime.fromtimestamp(1262401445.5)
datetime.utcfromtimestamp(1262401445)
datetime.fromtimestamp("a")
datetime.fromtimestamp(1262401445, std.datetime.timezone.utc)
datetime.fromisoformat("2010-01-02")
datetime.fromisoformat("2010-01-02T03:04:05")
datetime.fromisoformat("2010-01-02 03:04:05.123456")
datetime.fromisoformat("2010-01-02T03:04:05+02:00")
datetime.fromordinal(733774)
datetime.combine(date.date(), date.time())
datetime.min
datetime.max
datetime.now() > date
datetime.utcnow().year >= 2024
(datetime.now() - datetime.now()).days
datetime.foo
timedelta()
timedelta(1)
timedelta(1, 2, 3)
timedelta(hours=1.5)
timedelta(minutes=90)
timedelta(weeks=1)
timedelta(milliseconds=1)
timedelta(microseconds=0.5)
timedelta(microseconds=1.5)
timedelta(days=-1, seconds=5)
timedelta("a")
timedelta(foo=1)
str(delta)
delta
delta.days, delta.seconds, delta.microseconds
delta.total_seconds()
delta * 2
2 * delta
delta * 1.5
delta / 2
delta / delta
delta / timedelta(hours=1)
delta // timedelta(hours=1)
delta % timedelta(hours=1)
divmod(delta, timedelta(hours=1))
delta // 2
delta / 1.5
delta / 0
delta + delta
delta - timedelta(10)
-delta
+delta
abs(-delta)
delta > timedelta(1)
delta == timedelta(1)
delta < 1
bool(timedelta())
str(timedelta(-1))
str(timedelta(1, 0, 5))
delta.foo
date.date() - std.datetime.date(2010, 1, 1)
date.date() + timedelta(1)
date.date() < std.datetime.date(2011, 1, 1)
date.date() == date
date.date() < date
date.date().isoformat()
date.date().strftime("%Y")
date.date().weekday()
date.date().replace(day=5)
date.date().foo
std.datetime.date(2010, 1, 2) == date.date()
std.datetime.date(2010, 13, 2)
std.datetime.date.fromisoformat("2010-01-02")
std.datetime.time(1, 2)
std.datetime.time(1, 2, 3, 4)
std.datetime.time(1, 2).isoformat()
std.datetime.time(1, 2) < std.datetime.time(3)
std.datetime.timezone.utc
std.datetime.timezone(timedelta(hours=2))
std.datetime.timezone(timedelta(hours=2), "X")
str(std.datetime.timezone(timedelta(hours=-2, minutes=-30)))
date.replace(tzinfo=std.datetime.timezone.utc)
date.replace(tzinfo=std.datetime.timezone.utc).isoformat()
date.replace(tzinfo=std.datetime.timezone.utc) - date
date.replace(tzinfo=std.datetime.timezone.utc) < date
date.replace(tzinfo=std.datetime.timezone.utc) == date
date.replace(tzinfo=std.datetime.timezone.utc).timestamp()
date.replace(tzinfo=std.datetime.timezone.utc).astimezone(std.datetime.timezone(timedelta(hours=2)))
date.astimezone(std.datetime.timezone.utc)
date.replace(tzinfo=std.datetime.timezone(timedelta(hours=5, minutes=30))).strftime("%z %Z")
date.replace(tzinfo=5)
std.datetime.datetime is datetime
std.datetime.MINYEAR
# re
re.search(r"(\d+)-(\w+)", "ab 12-cd ef")
re.search(r"(\d+)-(\w+)", "ab 12-cd ef").group()
re.search(r"(\d+)-(\w+)", "ab 12-cd ef").group(1)
re.search(r"(\d+)-(\w+)", "ab 12-cd ef").group(1, 2)
re.search(r"(\d+)-(\w+)", "ab 12-cd ef")[2]
re.search(r"(\d+)-(\w+)", "ab 12-cd ef").groups()
re.search(r"(\d+)-(\w+)", "ab 12-cd ef").span()
re.search(r"(\d+)-(\w+)", "éé 12-cd ef").span(2)
re.search(r"(\d+)-(\w+)", "ab 12-cd ef").start(1)
re.search(r"(\d+)-(\w+)", "ab 12-cd ef").end()
re.search(r"(\d+)-(\w+)", "ab 12-cd ef").group(3)
re.search(r"(?P<n>\d+)(?P<x>z)?", "ab 12").groupdict()
re.search(r"(?P<n>\d+)(?P<x>z)?", "ab 12").groupdict("")
re.search(r"(?P<n>\d+)(?P<x>z)?", "ab 12").group("n")
re.search(r"(?P<n>\d+)(?P<x>z)?", "ab 12")["x"]
re.search(r"(?P<n>\d+)(?P<x>z)?", "ab 12").group("y")
re.search(r"(?P<n>\d+)(?P<x>z)?", "ab 12").groups()
re.search(r"(?P<n>\d+)(?P<x>z)?", "ab 12").lastgroup
re.search(r"(?P<n>\d+)(?P<x>z)?", "ab 12").lastindex
re.search(r"(?P<n>\d+)", "ab 12").expand(r"<\g<n>>")
re.search("x", "abc")
bool(re.search("b", "abc"))
re.match("b", "abc")
re.match("a", "abc")
re.match("A", "abc", re.I)
re.fullmatch("ab", "abc")
re.fullmatch("a.c", "abc").group()
re.findall(r"\d", "a1b2")
re.findall(r"(\w)(\d)", "a1b2")
re.findall(r"(\d)", "a1b2")
re.findall("é.", "éaéb")
[m.group() for m in re.finditer(r"\d", "a1b2")]
re.sub(r"\d", "#", "a1b2")
re.sub(r"\d", "#", "a1b2", 1)
re.sub(r"\d", "#", "a1b2", count=1)
re.sub(r"(\w)(\d)", r"\2\1", "a1b2")
re.sub(r"(?P<l>\w)(\d)", r"\g<l>-\g<2>", "a1b2")
re.sub(r"\d", lambda m: str(int(m.group()) * 2), "a1b2")
re.sub(r"\d", lambda m: 1, "a1b2")
re.sub("a", r"\5", "abc")
re.sub("x*", "-", "abxd")
re.subn(r"\d", "#", "a1b2")
re.split(r",\s*", "a, b,c")
re.split(r"(,)", "a,b,c")
re.split(r",", "a,b,c", 1)
re.split(r",", "a,b,c", maxsplit=1)
re.escape("a.b*c")
re.compile(r"\d")
re.compile(r"\d", re.I)
re.compile(r"\d").pattern
re.compile(r"\d").search("a1").group()
re.compile(r"\d").findall("a1b2", 2)
re.compile(r"\d").search("a1b2", 2)
re.compile(r"\d").match("a1", 1)
re.compile(r"\d").sub("#", "a1")
re.compile(r"(?P<a>\d)").groupindex["a"]
re.compile(r"(\d)").groups
re.compile("(")
re.compile("[")
re.compile("a**")
re.compile(1)
re.search("a", 1)
re.search("a", None)
re.search(b"a", "a")
re.search("a", b"a")
re.search(b"b", b"abc")
re.sub(b"b", b"\xff", b"abc")
re.findall(b"[\x80-\xff]", b"a\xffb\x80")
re.foo
re.search("(?i)ABC", "xabc").group()
re.search("a.c", "a\nc", re.S).group()
re.search("^b", "a\nb", re.M).group()
re.search("a b", "ab", re.X).group()
re.search("a b", "AB", re.X | re.I).group()
# std
std.os.path.join("a", "b")
std.os.path.join("a", "/b", "c")
std.os.path.join("a/", "b")
std.os.path.join("")
std.os.path.join("a", 1)
std.os.path.join()
std.os.path.basename("/a/b.c")
std.os.path.dirname("/a/b.c")
std.os.path.dirname("a")
std.os.path.dirname("//a")
std.os.path.split("/a/b/")
std.os.path.splitext("a/b.tar.gz")
std.os.path.splitext(".bashrc")
std.os.path.splitext("a.b/c")
std.os.path.normpath("a/../b/./c//d")
std.os.path.normpath("/../a")
std.os.path.normpath("")
std.os.path.normpath("//a")
std.os.path.normpath("///a")
std.os.path.normpath("../../a/..")
std.os.path.isabs("/a")
std.os.path.exists("/")
std.os.path.isdir("/")
std.os.path.isfile("/")
std.os.path.exists("/nonexistent")
std.os.path.getsize("/nonexistent")
std.os.path.commonprefix(["abc", "abd"])
std.os.path.commonpath(["/a/b", "/a/c"])
std.os.path.relpath("/a/b", "/a/c/d")
std.os.path.relpath("/a", "/a")
std.os.path.abspath("/a/../b")
std.os.path.foo
std["os.path"].join("a", "b")
std["os"].sep
std.os.sep
std.os.name
std.os.linesep
std.os.getenv("NONEXISTENT_VARIABLE")
std.os.getenv("NONEXISTENT_VARIABLE", "x")
std.os.environ.get("NONEXISTENT_VARIABLE")
type(std.os.getcwd())
std.os.foo
std.os.listdir("/nonexistent")
std.time.gmtime(0)
std.time.gmtime(1262401445).tm_hour
std.time.strftime("%Y-%m-%d", std.time.gmtime(0))
std.time.time() > 1e9
type(std.time.time())
std.time.mktime(std.time.gmtime(1000))
std.time.strptime("2020", "%Y").tm_year
std.math.pi
std.math.e
std.math.inf
std.math.ceil(1.2)
std.math.floor(-1.2)
std.math.trunc(-1.7)
std.math.floor(1e20)
std.math.sqrt(16)
std.math.sqrt(-1)
std.math.isqrt(17)
std.math.pow(2, 3)
std.math.log(std.math.e)
std.math.log(8, 2)
std.math.log2(8)
std.math.log10(1000)
std.math.log(0)
std.math.log2(2 ** 2000)
std.math.exp(0)
std.math.exp(1000)
std.math.sin(0)
std.math.cos(0)
std.math.atan2(1, 1)
std.math.hypot(3, 4)
std.math.degrees(std.math.pi)
std.math.radians(180)
std.math.factorial(20)
std.math.factorial(25)
std.math.factorial(-1)
std.math.gcd(12, 18)
std.math.lcm(4, 6)
std.math.comb(5, 2)
std.math.perm(5, 2)
std.math.fsum([0.1] * 10)
std.math.prod([1, 2, 3, 4])
std.math.isclose(0.1 + 0.2, 0.3)
std.math.isnan(float("nan"))
std.math.isinf(float("inf"))
std.math.isfinite(1.0)
std.math.copysign(1, -0.0)
std.math.fmod(-7, 3)
std.math.modf(3.25)
std.math.frexp(8.0)
std.math.ldexp(0.5, 4)
std.math.ceil("a")
std.math.foo
std.random.randint(5, 5)
0 <= std.random.random() < 1
std.random.choice([1])
std.random.choice([])
sorted(std.random.sample([1, 2, 3], 3))
std.json.loads('{"a": [1, 2.5, null, true, "x"]}')
std.json.loads('{')
std.json.loads('[1,]')
std.json.dumps({"a": [1, 2.5, None, True, "é"]})
std.json.dumps({"a": [1, 2]}, indent=2)
std.json.dumps({"a": [1, 2]}, indent="\t")
std.json.dumps("é", ensure_ascii=False)
std.json.dumps({"b": 1, "a": 2}, sort_keys=True)
std.json.dumps([1, 2], separators=(",", ":"))
std.json.dumps((1, 2))
std.json.dumps({1: 2, None: 3, True: 4, 1.5: 5})
std.json.dumps({(1, 2): 3})
std.json.dumps({1, 2})
std.json.dumps(date)
std.json.dumps({"d": date}, default=str)
std.json.dumps(float("inf"))
std.hashlib.md5(b"abc").hexdigest()
std.hashlib.sha1(b"abc").hexdigest()
std.hashlib.sha256(b"abc").hexdigest()
std.hashlib.sha512(b"abc").hexdigest()
std.hashlib.sha3_256(b"abc").hexdigest()
std.hashlib.new("sha224", b"abc").hexdigest()
std.hashlib.md5(b"abc").digest()
std.hashlib.md5("abc")
std.hashlib.md5().digest_size
std.hashlib.md5(s.encode()).hexdigest()
(h := std.hashlib.md5(), h.update(b"a"), h.update(b"bc"), h.hexdigest())[3]
std.string.ascii_letters
std.string.digits
std.string.hexdigits
std.string.punctuation
std.string.printable
std.string.capwords("hello  world")
std.urllib.parse.quote("a b/é&")
std.urllib.parse.quote("a/b", safe="")
std.urllib.parse.quote_plus("a b/c")
std.urllib.parse.unquote("a%20b%C3%A9")
std.urllib.parse.unquote("a+b")
std.urllib.parse.unquote_plus("a+b%2B")
std.urllib.parse.unquote("%E9", "latin-1")
std.urllib.parse.unquote("%E9")
std.urllib.parse.urlencode({"a": 1, "b": "x y", "c": [1, 2]})
std.urllib.parse.urlencode({"a": 1, "c": [1, 2]}, doseq=True)
std.urllib.parse.urlencode([("a", "é")])
std.urllib.parse.urlsplit("https://example.org/a?b=c#d")
std.urllib.parse.urlparse("https://example.org/a;p?b=c#d")
std.urllib.parse.urljoin("https://example.org/a/b", "../c")
std.urllib.parse.parse_qs("a=1&b=2&a=3&c=")
std.urllib.parse.parse_qsl("a=1&b=2&a=3&c=")
std.urllib.parse.parse_qsl("a=1&c=", keep_blank_values=True)
std.urllib.parse.urlunsplit(("https", "example.org", "/a", "b=c", ""))
std.urllib.parse.urldefrag("https://example.org/#a")
urlsplit(url)
urlsplit(url).hostname
urlsplit(url).port
urlsplit(url).username, urlsplit(url).password
urlsplit(url).netloc
urlsplit(url).path
urlsplit(url)[2]
urlsplit(url).geturl()
urlsplit(url)._asdict()
urlsplit(url)._replace(query="", fragment="").geturl()
urlsplit("//a:x/").port
urlsplit(url).foo
urlsplit("").hostname
std.urllib.foo
std.base64.b64encode(b"abcd")
std.base64.b64decode("YWJjZA==")
std.base64.b64decode(b"YWJjZA")
std.base64.b64decode("YWJj ZA==\n")
std.base64.b64decode("Y")
std.base64.urlsafe_b64encode(b"\xff\xfe\xfd")
std.base64.urlsafe_b64decode("__79")
std.base64.b32encode(b"abc")
std.base64.b32decode("MFRGG===")
std.base64.b32decode("MFRGG")
std.base64.b16encode(b"abc")
std.base64.b16decode("616263")
std.base64.b64encode("a")
list(std.itertools.chain([1], "ab"))
list(std.itertools.chain.from_iterable([[1], [2, 3]]))
list(std.itertools.islice(range(10), 3))
list(std.itertools.islice(range(10), 2, 8, 3))
list(std.itertools.islice(std.itertools.count(5), 3))
list(std.itertools.islice(std.itertools.cycle("ab"), 5))
list(std.itertools.repeat(1, 3))
list(std.itertools.accumulate([1, 2, 3]))
list(std.itertools.accumulate([1, 2, 3], lambda x, y: x * y))
list(std.itertools.takewhile(lambda x: x < 3, [1, 2, 3, 1]))
list(std.itertools.dropwhile(lambda x: x < 3, [1, 2, 3, 1]))
list(std.itertools.filterfalse(lambda x: x % 2, range(5)))
list(std.itertools.starmap(pow, [(2, 3), (3, 2)]))
list(std.itertools.zip_longest([1, 2, 3], "a", fillvalue="-"))
list(std.itertools.product([1, 2], "ab"))
list(std.itertools.product([0, 1], repeat=2))
list(std.itertools.permutations([1, 2, 3]))
list(std.itertools.permutations([1, 2, 3], 2))
list(std.itertools.combinations([1, 2, 3], 2))
list(std.itertools.combinations_with_replacement([1, 2], 2))
[(k, list(g)) for k, g in std.itertools.groupby("aabbb")]
[(k, len(list(g))) for k, g in std.itertools.groupby([1, 3, 2, 5], key=lambda x: x % 2)]
list(std.itertools.compress("abc", [1, 0, 1]))
list(std.itertools.pairwise("abc"))
std.functools.reduce(lambda x, y: x + y, l)
std.functools.reduce(lambda x, y: x + y, [], 5)
std.functools.reduce(lambda x, y: x + y, [])
std.functools.partial(int, base=2)("101")
std.functools.partial(max, 5)(1, 9)
sorted(l, key=std.functools.cmp_to_key(lambda x, y: y - x))
std.operator.add(1, 2)
std.operator.itemgetter(1)([5, 6])
std.operator.itemgetter(0, 2)([5, 6, 7])
std.operator.attrgetter("year")(date)
std.operator.methodcaller("upper")("a")
std.operator.contains([1], 1)
std.operator.not_(0)
sorted(d["nested"].items(), key=std.operator.itemgetter(0))
std.textwrap.wrap("The quick brown fox jumps over the lazy dog", 15)
std.textwrap.fill("The quick brown fox jumps over the lazy dog", width=20)
std.textwrap.shorten("The quick brown fox jumps over the lazy dog", 20)
std.textwrap.shorten("The quick brown fox jumps over the lazy dog", width=20, placeholder="...")
std.textwrap.dedent("  a\n    b\n  c\n")
std.textwrap.indent("a\nb\n\nc", "> ")
std.textwrap.wrap("a well-known-phrase and averyveryverylongword", 10)
std.textwrap.wrap("one -- two--three", 6)
std.textwrap.wrap("abc def", 0)
std.textwrap.wrap("aaa bbb ccc ddd", 7, max_lines=1)
std.textwrap.wrap("aaa bbb", 7, initial_indent="* ", subsequent_indent="  ")
std.unicodedata.normalize("NFKD", "é ﬁ")
std.unicodedata.normalize("NFC", "e\u0301")
std.unicodedata.normalize("foo", "a")
std.unicodedata.category("a")
std.unicodedata.category("é1")
std.unicodedata.east_asian_width("日")
std.unicodedata.combining("\u0301")
std.unicodedata.normalize("NFKD", u).encode("ascii", "ignore").decode()
std.html.escape("<a href='x'>&\"</a>")
std.html.escape("<a \"b\">", quote=False)
std.html.unescape("&lt;a&gt; &amp;amp; &#39; &eacute;")
std.collections.Counter("abca")
std.collections.Counter("abca").most_common(1)
std.collections.Counter("abca").most_common()
std.collections.Counter("abca")["z"]
std.collections.Counter("ab") + std.collections.Counter("b")
std.collections.Counter(a=3) - std.collections.Counter(a=1)
std.collections.OrderedDict([("a", 1)])
std.collections.defaultdict(list)["a"]
std.collections.defaultdict(int, a=1)
std.collections.namedtuple("P", "x y")(1, 2)
std.collections.namedtuple("P", ["x", "y"])(1, y=2).y
std.sys.maxsize
std.sys.byteorder
# arguments, fields and numbers that are not right
"".join(**{"a":1}, **{"a":2})
"".join(*1)
"".join(**1)
[].append(*1)
[].append(a=1,**{"a":1})
datetime(a=1, **{"a":2})
datetime.strptime(*3)
datetime.now(*3)
std.datetime.date(*3)
(lambda x:x)(*3)
(lambda x:x)(a=1,**{"a":2})
abs(*3)
str(*3)
dict(*3)
dict(**3)
[*3]
{*3}
(*3,)
print(*3)
max(*3)
{**3}
3(*4)
None(*4)
KeyError(*3)
std.math.pi(*3)
int.from_bytes(*3)
"a".format(*3)
dict.fromkeys(*3)
str.join(*3)
(lambda **k: k)(**{1: 2})
datetime(2020,1,1,foo=1)
datetime(2020,1,1,year=1)
datetime(1,2,3,4,5,6,7,8,9)
"{!".format(1)
"{!r".format(1)
"{a:{b".format(a=1)
"{0!r:".format(1)
"{0!r".format(1)
"{0!rr}".format(1)
"{0!}".format(1)
"{0!x}".format(1)
"{a{b}}".format(a=1)
"{0[a}b]}".format({"a}b":5})
"{0[a]".format(1)
"{0:}}".format(1)
"{0!r}}".format(1)
"{0!r:}}".format(1)
"{0[{a}]}".format({"{a}":3})
"{0[a!b]}".format({"a!b":3})
"{}{".format(1)
"{0:{1}}}".format(1,2)
"{0:{{}}}".format(1)
"{0!:}".format(1)
format(1.5,"99999999999999999999")
format("a","9999999999999999999999")
format("a",".9999999999999999999999")
"%99999999999999999999s"%1
"%.99999999999999999999s"%1
"%.3000000000f"%1.0
format(1.0,".3000000000f")
"%.3000000000d"%1
"%.99999999999d"%1
std.math.ceil(None)
std.math.sin("a")
std.math.isnan(None)
std.math.hypot("a")
(1+2j)/(0j)
(0j)**-1
(1+2j)**2
(1+2j)**-3
(1+2j)**0.5
(1+2j)**101
(1+2j)/(1-3j)
2/(1+1j)
(1+1j)**(2+1j)
(0j)**0
(0j)**2
(0j)**(1+1j)
(3+0j)**-200
"\ud800"
"a\ud800b".upper()
"\ud800\udc00"
len("\ud800")
list("\udc80a")
"\ud800".encode("utf-8", "surrogatepass")
"a\tb".isascii()
b"\t\n"
"\x7f".isascii()
abs is abs
abs == len
[].append == [].append
timedelta(microseconds=2.5)
timedelta(microseconds=-1.5)
timedelta(milliseconds=0.0005, microseconds=1)
timedelta(days=0.1, hours=0.1, microseconds=0.5)
re.sub(r"\d", lambda m: 1, "1b2")
re.sub(r"\d", lambda m: None, "1b2")
re.sub(b"a", lambda m: "x", b"abc")
re.sub("a|b", lambda m: m[0] * 2, "abcab")
zip(1, [1])
sorted()
sorted([1], None)
urlsplit("//a:99999/").port
urlsplit("//a:80/").port
urlsplit("//a:/").port
urlsplit("//[::1]:80/").port
urlsplit("//[::1]/").port
getattr(urlsplit("//a:x/"), "port", 1)
std.random.choice("")
std.random.choice(())
std.collections.Counter("abcab")
std.collections.Counter({"a": 1, "b": 3, "c": 2})
std.collections.Counter({"a": 1, "b": "x"})
max((i for i in l), default=1)
(lambda f, n: f(f, n - 1) + 1 if n else 0)(lambda f, n: f(f, n - 1) + 1 if n else 0, 50)
(lambda f: [f(f)])(lambda f: [f(f)])
(lambda f: max(f(f) for x in "ab"))(lambda f: max(f(f) for x in "ab"))
sorted({'a': 1}.keys() ^ {'b'})
{'a': 1}.items() - {('a', 1)}
{1, 2} - [1]
{1: 2} - {1}
# numbers at the limits, and special methods
'%5%' % ()
'%5%' % 1
'%5%' % {}
'%(a)%' % {'a':1}
'%-%' % (1,)
'%.3%' % (1,)
'%l%' % (1,)
'%*%' % (1,)
'%*%' % (1,2)
'%% %s' % (1,)
b'%5%' % ()
b'%5%' % 1
b'%(a)%' % {'a':1}
b'%*%' % (1,)
"a" % b"a"
"a" % b""
"a" % slice(1,2)
"a" % range(3)
"a" % {1}
"a" % 1
"a" % "b"
"a" % int
"a" % std.math
"a" % {}.keys()
"a" % std.datetime.date(2020,1,1)
"a" % []
"%s" % b"a"
"%(a)s" % b"a"
"%(a)s" % range(2)
"%(a)s" % {1}
"%(a)s" % "x"
b"a" % b"a"
b"a" % "a"
b"a" % []
"a" % len
"a" % ()
"a" % (1,)
"a" % None
"a" % complex(1)
"a" % str
'%c' % 1.5
'%c' % b"a"
'%c' % True
'%5.1c' % 'a'
'%05c' % 'a'
b'%c' % 'a'
b'%c' % 256
b'%c' % b'ab'
b'%c' % b'a'
b'%c' % 300
b'%s' % 'a'
b'%a' % 'é'
b'%r' % 'é'
b'%d' % 'é'
format("a", " x")
format("a", "#x")
format("a", "=x")
format("a", "+x")
format("a", "+")
format("a", " ")
format("a", "=5")
format("a", ",x")
format("a", ",s")
format("a", ",")
format("a", "_")
format(1, "+s")
format(1, ".3s")
format(1.0, "+s")
format(1.0, ",s")
format(1, ",s")
format(1, ",c")
format(1, ",n")
format(1.5, ",n")
(5).__add__("a")
(5).__add__(1.0)
(5.0).__add__("a")
(5.0).__add__(1)
(5.0).__pow__("a")
(5).__lt__("a")
(5).__eq__("a")
(5).__lt__(5.5)
(5.0).__lt__(6)
"a".__eq__(1)
"a".__lt__(1)
"a".__lt__("b")
"a".__add__(1)
"a".__mod__(1)
"a".__mul__("b")
[1].__add__(1)
[1].__eq__(1)
[1].__lt__(1)
[1].__mul__("a")
(1,).__add__([1])
(1,).__lt__([1])
{1}.__and__([1])
{1}.__and__({1})
{1}.__or__([1])
{1}.__le__([1])
{1:2}.__or__([1])
{1:2}.__or__({3:4})
{1:2}.__eq__(1)
{1:2}.__lt__({})
b"a".__add__(1)
b"a".__add__("a")
b"a".__eq__("a")
b"a".__mod__("a")
std.datetime.date(2020,1,1).__sub__(1)
std.datetime.date(2020,1,1).__add__(1)
std.datetime.date(2020,1,1).__eq__(1)
std.datetime.date(2020,1,1).__lt__(1)
timedelta(1).__lt__(1)
timedelta(1).__mul__("a")
None.__eq__(1)
None.__eq__(None)
None.__ne__(1)
None.__lt__(1)
(1).__truediv__(0)
(1).__divmod__("a")
(1).__and__("a")
(1).__and__(1.0)
True.__and__(False)
True.__and__(1)
(1).__pow__("a")
(1).__lshift__("a")
range(3).__eq__(1)
range(3).__eq__(range(3))
range(3).__lt__(range(3))
{}.keys().__and__([])
{}.keys().__lt__([])
(1).__contains__(1)
[1].__sub__
"a".__sub__
{1}.__add__
{}.__add__
(1.0).__and__
b"a".__sub__
(1).__getitem__
"a b".split(None, 2**63)
"a b".split(" ", -2**63-1)
"a b".splitlines(2**63)
"a b".splitlines([])
"a b".splitlines(1.0)
b"a b".splitlines([])
"ab".replace("a","b",2**63)
"ab".zfill(2**63)
"ab".zfill(-2**63)
"ab".ljust(2**63)
"ab".ljust(2**63,"")
"ab".ljust(5,"")
"ab".ljust("",5)
b"ab".ljust(5,"")
b"ab".ljust(5,b"")
b"ab".ljust(5,"a")
b"ab".ljust(2**63,b"")
"ab".expandtabs(2**31)
"ab".expandtabs(2**63)
"ab".expandtabs(-2**31)
"ab".expandtabs(-2**31-1)
[1].insert(2**63,1)
[1].insert(-2**63,1)
[1].pop(2**63)
[].pop(2**63)
chr(2**31)
chr(2**63)
chr(1114112)
chr(2**31-1)
chr(-2**31-1)
[1].index(1,2**70)
"abc".find("c",-2**70)
"abc".count("c",0,2**70)
b"abc".find(256)
b"abc".find(2**63)
b"abc".find(-1)
b"abc".count(256)
b"abc".count(97)
b"abc".index(97)
b"ab".hex("long")
b"ab".hex("")
b"ab".hex("é")
b"ab".hex(1)
b"ab".hex(b":")
b"ab".hex(":",2**31)
b"ab".hex(":",2**63)
b"abcd".hex(":",0)
b"abcd".hex(None)
b"abcd".hex(b"ab")
b"".hex("long")
round(1.5,2**63)
round(1.5,2**31)
round(1.5,2**40)
round(1.5,-2**40)
enumerate([1],2**63)
list(enumerate([1,2],2**63-1))
list(enumerate([1],2**70))
list(enumerate([1],-2**70))
enumerate([1],1.5)
int("12",-2**63)
int("12",2**63)
int("12",37)
int("12",1)
int(12,10)
bytes(-2**63)
bytes(2**63)
bytes(-2**70)
bytes([2**63])
bytes([-1])
bytes([1.5])
(5).to_bytes(2**63,"big")
(5).to_bytes(-1,"big")
(5).to_bytes(-1,"x")
(5).to_bytes(1,"x")
(500).to_bytes(1,"x")
(500).to_bytes(1,"big")
(5).to_bytes("a","x")
(5).to_bytes(1,5)
"a".encode("utf-8",2**63)
"%*d" % (2**63,1)
"%*d" % (-2**63,1)
"%.*d" % (2**63,1)
"%.*d" % (2**31,1)
"%.*d" % (-2**31,1)
"%.*d" % (-2**31-1,1)
"%9223372036854775808d" % 1
list(std.itertools.islice([1,2,3],2**63))
list(std.itertools.islice([1,2,3],-1))
list(std.itertools.islice([1,2,3],"a"))
list(std.itertools.islice([1,2,3],-1,2))
list(std.itertools.islice([1,2,3],"a",2))
list(std.itertools.islice([1,2,3],1,-2))
list(std.itertools.islice([1,2,3],1,"a"))
list(std.itertools.islice([1,2,3],1,2,-1))
list(std.itertools.islice([1,2,3],1,2,0))
list(std.itertools.islice([1,2,3],1,2,"a"))
list(std.itertools.islice([1,2,3],"a","a","a"))
list(std.itertools.islice([1,2,3],-1,-1,-1))
list(std.itertools.islice([1,2,3],1,2**63))
list(std.itertools.islice([1,2,3],2**63,1))
list(std.itertools.islice([1,2,3],1,2,2**63))
list(std.itertools.islice([1,2,3],1.0))
list(std.itertools.islice([1,2,3],True))
list(std.itertools.combinations([1],-2**63))
list(std.itertools.combinations([1],-2**70))
list(std.itertools.combinations([1],-1))
list(std.itertools.combinations_with_replacement([1],-1))
list(std.itertools.permutations([1],-1))
list(std.itertools.permutations([1],2**63))
list(std.itertools.permutations([1],"a"))
list(std.itertools.permutations([1],1.0))
list(std.itertools.product([1],repeat=-1))
list(std.itertools.repeat(1,2**63))
list(std.itertools.repeat(1,-5))
list(std.itertools.tee([1],-1))
list(std.itertools.tee([1],2**63))
re.sub("a","b","aaa",2**63)
re.sub("a","b","aaa",-1)
re.split("a","aaa",2**63)
re.split("a","aaa",-1)
re.search("(a)","a").group(2**63)
re.search("(a)","a").group(-2**70)
slice(1).indices(-1)
[1,2,3][::2**70]
[1,2,3][::-2**70]
"abc"[::2**70]
std.random.sample([1],-1)
std.random.sample([1],2**63)
sorted(std.random.sample(["a", "b"], 3, counts=[1, 2]))
std.random.sample(["a", "b"], 3, counts=[1])
std.random.sample({"a": 1}, 1)
0 / -big
1 >> 2**63
-1 >> 2**63
0 << 2**63
"ab".center(2**63,"ab")
"ab".center("x","ab")
"ab".center(1.5)
std.datetime.date(2**31,1,1)
std.datetime.date(2**63,1,1)
std.datetime.date(-2**63-1,1,1)
std.datetime.date(-2**31-1,1,1)
std.datetime.date(1,"a",2**31)
std.datetime.date(1,2**31,"a")
std.datetime.date(1,1.5,1)
datetime(2020,1,1).replace(year=2**31)
datetime(2020,1,1).replace(hour=2**63)
timedelta(2**31)
timedelta(2**63)
timedelta(-2**31)
timedelta(-2**31-1)
timedelta(1000000000)
timedelta(-1000000000)
timedelta(days=1e9)
timedelta(days=1e20)
timedelta(days=float("nan"))
timedelta(days=float("inf"))
timedelta(seconds=2**63)
timedelta(seconds=1e18)
timedelta(weeks=2**63)
timedelta(microseconds=2**70)
timedelta(milliseconds=2**63)
timedelta(1)*float("nan")
std.datetime.date(2020,1,1)-timedelta(10000000)
datetime(2020,1,1)+timedelta(10000000)
int(timedelta(1))
float(timedelta(1))
round(timedelta(1))
timedelta(days=[])
timedelta(hours=None)
std.datetime.time(24)
std.datetime.time(2**31)
std.datetime.time(2**63)
std.datetime.timezone(timedelta(2**31))
timedelta(1)//0
timedelta(1)/0
timedelta(1)/0.0
timedelta(1)%timedelta(0)
timedelta(1)//timedelta(0)
timedelta(1)/timedelta(0)
timedelta(1)//1.5
timedelta(1)%2
abs(timedelta(-1))
divmod(timedelta(1),timedelta(hours=5))
round(1.5, 2**63)
round(1.5, -2**40)
range(5)[5:1]
range(5)[2::2]
range(10, 0, -3)[::-1]
"\ud800z"[0]
"\ud800z"[-1]
"\ud800z"[::-1]
std.math.hypot(123456.789, 0.1)
std.math.hypot(1e16, 1e16)
std.math.hypot(3, 4, 12)
std.math.hypot()
std.math.dist((1, 2.5), (4, 6))
complex(0.1, -0.0)
complex(-0.0, -0.0)
(-0.0) ** -float("inf")
0.5 ** float("inf")
(-7) ** float("nan")
1 ** float("nan")
{1.0} & {1}
{1} & {1.0, 2}
{1.0, 3} & {1}
{1}.intersection([1.0, 1])
{1}.intersection([[1]])
{1: 2}.keys() & [1.0, 5]
{1: 2}.items() ^ [(1, 2), 3]
[1, 2] - {1: 1}.keys()
{1: 1}.keys() | 5
{}.pop([])
{}.pop([], 5)
{1: 2}.pop([], 5)
sum(2.5, "x")
sum([], "x")
b"".decode("bad-encoding")
str(b"", "bad-encoding")
std.textwrap.wrap("a b", False)
std.textwrap.wrap("a b", -5)
std.textwrap.wrap("a b", 2**70)
std.textwrap.wrap("a b c d", 5, max_lines=0)
std.textwrap.wrap("a b c d", 3, max_lines=1, placeholder="...")
std.textwrap.shorten("a b", 2**63)
std.math.log(big)
std.math.log(2**2000)
std.math.log2(10**400)
std.math.log10(10**400)
b"%5s|" % b"\xff\xfe"
b"%.1s|" % b"\xff\xfe"
"a".upper
[].append
(5).bit_length
date.strftime
delta / 0.0
datetime(2020, 1, 1).strftime("\ud800")
-2**63 // -1
abs(-2**63)
-(-2**63)
(-2**63) % 10
hash(-2**63)
str(-2**63)
f"{-2**63:,}"
(-2**63).bit_length()
{-2**63: 1}[-2**63]
int("-9223372036854775808") == -2**63
[0, 1, 2][-2**63:2]
range(3)[-2**63:]
# dates, encodings and numbers in strings
complex(" ( 1+2j ) ")
complex("1e3-2.5E-1j")
complex("nan+infj")
complex("j")
complex("-J")
complex("٣")
complex("1+")
complex("1 + 2j")
complex("1-2-3j")
complex("")
complex(1, "2")
complex("1", 2)
complex(1, None)
std.urllib.parse.unquote("abc", "x")
std.urllib.parse.unquote("%41", "x")
std.urllib.parse.unquote("%ff", "ascii", "bad")
std.urllib.parse.unquote_plus("a+b", "")
bytes("a", 5)
bytes(1, "utf-8")
bytes(1, 5, 5)
std.json.dumps({None: 0, True: 1}, sort_keys=True)
std.json.dumps({"b": {"d": 1, "c": 2}, "a": [{"f": 1, "e": 2}]}, sort_keys=True)
std.json.dumps({2: 0, 1: 1}, sort_keys=True)
re.sub("a", r"\g<x>", "b")
re.sub("a", r"\2", "b")
date.strftime("%10Y|%_5d|%-H|%^b|%#B|%#p|%^A|%05m|%3q|%-3d|%20F|%12s|%")
date.strftime("%_H|%0e|%-e|%-j|%^c|%5n|%5%|%P|%G-%V-%u|%C|%g|%U|%W|%w|%k|%l")
datetime.strptime("2020 10 1", "%Y %W %w")
datetime.strptime("2020 10 0", "%Y %U %w")
datetime.strptime("2020 0 1", "%Y %W %w")
datetime.strptime("2020 10 Mon", "%Y %U %a")
datetime.strptime("2020-W53-5", "%G-W%V-%u")
datetime.strptime("2020-W01-1", "%G-W%V-%u")
datetime.strptime("2020-W01", "%G-W%V")
datetime.strptime("2020-01-1", "%Y-%V-%u")
datetime.strptime("01-1", "%V-%u")
datetime.strptime("01", "%V")
datetime.strptime("2020-01-1-005", "%G-%V-%u-%j")
datetime.strptime("2020 366", "%Y %j")
datetime.strptime("2019 366", "%Y %j")
datetime.strptime("Feb 29", "%b %d")
datetime.strptime("Feb 28", "%b %d")
datetime.strptime("2019-02-29", "%Y-%m-%d")
datetime.strptime("20200102", "%Y%m%d")
datetime.strptime("2020112", "%Y%m%d")
datetime.strptime("12:05 AM", "%I:%M %p")
datetime.strptime("12:05 pm", "%I:%M %p")
datetime.strptime("1:05 PM", "%I:%M %p")
datetime.strptime("13:05 PM", "%I:%M %p")
datetime.strptime("1:05", "%I:%M")
datetime.strptime("1.5", "%S.%f")
datetime.strptime("1.1234567", "%S.%f")
datetime.strptime("60", "%S")
datetime.strptime("2020-01-01T00:00:00+01:30", "%Y-%m-%dT%H:%M:%S%z")
datetime.strptime("2020-01-01 -0530", "%Y-%m-%d %z")
datetime.strptime("2020-01-01 Z", "%Y-%m-%d %z")
datetime.strptime("2020-01-01 z", "%Y-%m-%d %z")
datetime.strptime("+01:3015", "%z")
datetime.strptime("+01:30:15", "%z")
datetime.strptime("2020-01-01 UTC", "%Y-%m-%d %Z")
datetime.strptime("2020-01-01 CET", "%Y-%m-%d %Z")
datetime.strptime("Thu, 02 Jan 2020 03:04:05 GMT", "%a, %d %b %Y %H:%M:%S %Z")
datetime.strptime("SEPTEMBER 3, 2020", "%B %d, %Y")
datetime.strptime("Sat Jan  2 03:04:05 2010", "%c")
datetime.strptime("01/02/10 03:04:05", "%x %X")
datetime.strptime("2020  01", "%Y %m")
datetime.strptime("2020 01", "%Y  %m")
datetime.strptime("202001", "%Y %m")
datetime.strptime("2020 01x", "%Y %m")
datetime.strptime("a.b(2020)", "a.b(%Y)")
datetime.strptime("axb(2020)", "a.b(%Y)")
datetime.strptime("100%", "%f%%")
datetime.strptime("٢٠٢٠", "%Y")
datetime.strptime("2020 2020", "%Y %Y")
datetime.strptime("2020", "%e")
datetime.strptime("2020", "% Y")
datetime.strptime("2020", "%.")
datetime.strptime("2020", "%é")
datetime.strptime("2020", "%Y%")
datetime.strptime("0000", "%Y")
datetime.strptime("", "")
-std.collections.Counter("aab")
+std.collections.Counter(a=1, b=-2, c=0)
-std.collections.Counter(a=1, b=-2)
~std.collections.Counter("aab")
# typical filters
width >= 1000 and height >= 1000
width / height > 1.5
extension in ("jpg", "png") and "1girl" in tags
date > datetime(2010, 1, 1) and score >= 40
"cat" in tags or "dog" in tags
not any(t.startswith("blue") for t in tags)
len(tags) > 2
tags and tags[0] == "cat"
d.get("name", "").split()[0]
d["nested"]["k"][0] + 1
"/".join(url.split("/")[3:5])
url.rpartition("/")[2].partition("?")[0]
(s.lower().replace(" ", "-") + ".txt")
[t for t in tags if " " not in t]
{t: len(t) for t in tags}
" ".join(w.capitalize() for w in "a bc".split())
f"{score:03}_{s[:5]}"
"%s-%03d" % (extension, score)
date.strftime("%Y") + "/" + str(date.month).zfill(2)
round(width / height, 2)
min(width, height) > 1000 if width else False
sum(len(t) for t in tags)
sorted(tags, key=len)[-1]
"landscape" if width > height else "portrait" if width < height else "square"
'''

FORMAT_INT = r"""
|d|5|<5|>5|^5|=5|05|+|-| |+5|+05|*^9|#x|x|X|#X|o|#o|b|#b|c|n|e|.2e|f|.1f|g|%|.0%|,|_|_x|_b|,d|010,|010_|+,|#010x|#010b|08b|*<8,
|_d|_o|_X|010_x|#010_x|0>5|0<5|é>5|^+7|=+7| =7|+=7|+x|-5|<|>|1|0|00|20,d|020,d|5c|05c|s|.2|.2d|,x|,b|,n|_c|__|,,|_,|,_|y|5 |é|{|5y|=c|#c|+c|#|z|#d|#,
"""
FORMAT_FLOAT = r"""
|f|.0f|.1f|.2f|.10f|.20f|F|e|.0e|.3e|E|.3E|g|.0g|.1g|.3g|.10g|.17g|G|n|%|.1%|.0%|10|<10|>10|^10|=10|010|010.2f|+|+.1f| |-|,|,.2f|_|_.1f|15,.2f|015,.2f|*^15.3f|#.0f|#g|#.3g|#|#.0e|.0|.1|.2|.3|.5|.10|.16|.17|.20|5.1f|+010.1f|=+10.1f|0=10|d|x|s|c|b|y|.f|.|1.|,e|,g|,%|_e|,n|.3n|.3F|.99999999999|99999999999999999999|,.3000000000f
"""
FORMAT_STR = r"""
|s|10|<10|>10|^10|=10|010|.2|.0|10.2|*^10|*^10.3s|10s|é<8|{<8|0>8|^|d|f|x|c|+|-| |#|,|_|,s|y|.|.s|5.|0|05s|=5s|^9.1|99999999999999999999
"""

FORMAT = [
    (["0", "5", "-5", "97", "255", "1234567", "-1234567", "big", "True"], FORMAT_INT),
    (["0.0", "-0.0", "1.0", "1.5", "2.5", "15.0", "-3.14159", "100.0", "1234567.891", "1e16", "1e-7",
      "1.5e300", "0.1", "9.995", "float('inf')", "float('-inf')", "float('nan')"], FORMAT_FLOAT),
    (["''", "'a'", "'abcde'", "'éà日'"], FORMAT_STR),
    (["None", "[1, 2]", "(1,)", "{'a': 1}", "b'a'", "...", "delta", "int", "len"], "||5|s|>10"),
    (["date"], "||%Y|%Y-%m-%d %H:%M:%S|%d.%m.%y|%%|%B %d, %Y|%I:%M %p|%j|>5|5|é%Yé|%-d|%s"),
    (["date.date()"], "||%Y-%m-%d|%H"),
    (["date.time()"], "||%H:%M|%Y"),
    (["1j", "1+2j", "-1.5-2.5j"], "||.2f|10|+|e|g|<10|05|d|,"),
]

SYNTAX = r'''
x++
a b
(a b)
(a b
(a
foo(a, b
[1, 2
{1: 2
a)
(a]
a = 1
(a = 1)
f(a = 1 for a in b)
(a.b = 1)
(a + 1 = 2)
(a() = 1)
(1 = 2)
(True = 1)
f(True=1)
f(1=2)
f(a.b=2)
f(a=1, 2)
f(**a, 2)
f(**a, *b)
f(a=1, a=2)
f(x for x in y, 1)
f(1, x for x in y)
a if b
a if b else
(a if b)
a if b, c
1a
1_
0x
0xg
0b2
0o8
01
00
0_1
1__0
1e
1e+
1.5.5
"abc
'abc
"""abc
"abc" b"x"
b"é"
"\x1"
"\u12"
"\N{foo}"
"\U00110000"
a $ b
a ? b
a ! b
!a
a \ b
a := 1
(a.b := 1)
(a[0] := 1)
(1 := 1)
(a, b := 1)
[*a for a in b]
[a, b for a in c]
{**a for a in b}
{*a: 1}
{a: *b}
{a:}
{a: 1, b}
{a: 1, b: }
{a, b: 1}
{1: 2, **}
(*a)
(**a)
*a
*a, b
print "x"
a and
and a
a or or b
not
a not b
a is
a in
a not in
a ==
a = = b
a <> b
a === b
a => b
a =< b
a && b
a || b
lambda x: 
lambda x y: x
lambda x, x: x
lambda x=1, y: x
lambda *: x
lambda *a, *b: x
lambda **k, a: x
a.
a.1
a..b
a[
a[]
a[1
a[1:2:3:4]
()()
(,)
[,]
(a,,b)
f(,)
f(a,,b)
f(a b)
[a b]
{a b}
{a: b c: d}
a; b
a:
return a
yield a
(yield a)
await a
if a: b
for x in y
[x for]
[x for x]
[x for x in]
[x for x in y if]
[x for 1 in y]
[x for f() in y]
[x for x in a, b]
[x for x in y for]
[x y for x in z]
class
None = 1
(None = 1)
a.None
f(None=1)
f"{"
f"{a"
f"}"
f"{}"
f"{ }"
f"{a!x}"
f"{a!}"
f"{a!r"
f"{a b}"
f"{a:{b}"
f"{a:{b:{c}}}"
f"{a:{b:{c:{d}}}}"
f"{a+}"
f"{(a}"
f"{a)}"
f"{#}"
f"{a=!}"
f"{lambda x: 1}"
f"{a['b}"
f"{*a}"
f"{a = 1}"
f"{a;b}"
f"a {b"
f"{a}}"
(a, b
a, b)
[a, b)
{a, b]
"a" "b
a "b"
(a "b")
1 2
(1 2)
"a" 1
a.b c
f(a) b
(f(a) b)
“a”
a – b
a b
é b
é²
€
.5.
..
...a
-
~
a -
a *
a ** 
* a
/ a
a @
@a
a //
@
#
del a
assert a
import os
from a import b
global a
pass
a if b else c d
(a if b else c d)
a, b c
[a, b c]
[a for a in b c]
{x: y for x in z, 1}
{x: y, for x in z}
[x, for x in z]
(x, for x in z)
(x, y for x in z)
{x: y z}
f(a, b=c d)
f(a, b=c, d e)
f(a=)
f(=a)
f(a==)
f(**)
f(*)
f(a, *)
a[b c]
a[b, c d]
a[b:c d]
a["b]
a['b'
a == 'x' and (b == 'y'
a == 'x' and b == 'y')
a in ('x' 'y', b
width > 100 and height > 
width >= and height
score > 5 AND rating == 'e'
rating = 'e'
rating == e'
rating == 'e''
not
date > datetime(2020, 01, 01)
date > datetime(2020 1, 1)
extension in ('jpg', 'png'
extension in 'jpg', 'png')
extension == "jpg" or "png
"a" if x else
if x
else x
x else y
x if y else z else
x if if
"foo".upper(
"foo".upper(]
{'a': 1, 'b': 2
{'a': 1 'b': 2}
{'a': 1, 'b' 2}
{'a' 1}
{'a'=1}
{a=1}
[a=1]
[a:=1, b=2]
((((a)))
(((a))))
f(a)(b
1if 2else 3
1 if 2 else3
0xfor x
1or 2
1in x
1.real
1..real
1 .real
1_000_
0b
0o
0777
0b12
1ee
1jj
b'\xff\x'
'\x'
rb'\x'
u'\u'
(c d)
(b, c d)
f(b, c d)
f(b, c 1)
(b, c 1)
(b, 1 c)
(a if b else 1 c)
a[b, 1 2]
a[c d]
a[b:1 2]
f(b=c d)
f(b=1 2)
[b, c d]
[c d, b]
{b, c d}
{b: c d}
{b: 1 2}
{c d: 1}
f(a, c d)
f(*c d)
f(**c d)
(a or c d)
(a + c d)
(not c d)
(lambda: c d)
(a.b c d)
(a if b else c.d e)
(b, c.d e)
a[b, c.d e]
(a if c d else e)
(c d if a else b)
(x for x in c d)
[x for x in a if c d]
[c d for x in a]
(a, b c, d)
f(a)(c d)
((c d))
(yield c d)
(a := c d)
a[(c d)]
f((a, c d))
(a if b else (c d))
{"a": 1, "b" 2}
{'a': 1, 'b' 2, 'c': 3}
{'b' 2}
{b 2}
{'a': 1, b c}
{'a': b 'b': 2}
{'a': b c}
f(a, 1=2)
f(a[0]=2)
f(a()=2)
(1=2)
[a.b=2]
f(1=2, a)
f((a)=2)
f(a+b=2)
f(-a=1)
f(not a=1)
f(a if b else c=1)
f("a"=1)
f(1==2=3)
f(a==b=3)
f(x=1=2)
f(a.b=2 for a in b)
f(a.b =c d)
f(1=c d)
f(a b, c=1)
f(b=c d, e)
a[b c:1]
a[1:2, c d]
a[:c d]
a[::c d]
(b, c d) + (e f)
"{" "a" b
(a b if c else d)
(a b, c)
(1 if a else b, c d)
(a if b else c, c d)
{a, b c}
{**a, b c}
{a: b, c d}
{a: b, c d: e}
(*a, b c)
(b, *a c)
'''.split("\n")[1:-1]

SYNTAX_MORE = [
    "", " ", " a", "\ta", "a\nb", "(a\nb)", "\n", "\n a", "# c", "a \\ ", "(a\n", "\n(a", "(\n\na b)", "a\n+",
    '"a\nb"', "'''a\nb", '"""a\n', "a\x0cb", 'f"""{a\nb}"""', 'f"{a\nb}"', "a\u200bb", "'a\\\nb",
]


class ModuleProxy():
    """util.ModuleProxy, without NONE"""

    def __getitem__(self, key):
        __import__(key)
        return sys.modules[key]

    __getattr__ = __getitem__


def new_globals():
    """util.GLOBALS, and the names of the table: an expression in a lambda or in a generator does not
    see the local variables of eval()"""
    names = {
        "datetime" : datetime.datetime,
        "timedelta": datetime.timedelta,
        "re"       : re,
        "std"      : ModuleProxy(),
        "urlsplit" : urllib.parse.urlsplit,
    }
    names.update(eval(NAMES.strip(), dict(names)))
    return names


def split_expressions(text):
    """The expressions are one per line, except those with a line break in them"""
    current = ""
    for line in text.strip("\n").split("\n"):
        if not current and line.startswith("# "):
            continue
        current += line
        try:
            compile(current, "<expr>", "eval")
        except SyntaxError as exc:
            if exc.msg.startswith(("unterminated", "EOL", "EOF", "f-string: expecting '}'")) \
                    or "unexpected EOF" in exc.msg:
                current += "\n"
                continue
            raise SystemExit(f"{current!r}: {exc}")
        yield current
        current = ""


def result(call):
    try:
        return {"value": call()}
    except Exception as exc:
        return {"error": f"{type(exc).__name__}: {exc}"}


# what is different in every process, or has an address
ADDRESS = re.compile(r" at 0x[0-9a-f]+")


def main():
    warnings.simplefilter("ignore")

    table = [
        [expr, result(lambda: ADDRESS.sub("", repr(eval(expr, new_globals()))))]
        for expr in split_expressions(EVAL)
    ]
    write("eval.json", table)

    names = new_globals()
    table = []
    for values, specs in FORMAT:
        for value in values:
            x = eval(value, names)
            for spec in dict.fromkeys(specs.strip("\n").replace("\n", "|").split("|")):
                table.append([value, spec, result(lambda: format(x, spec))])
    write("format.json", table)

    table = []
    for source in dict.fromkeys(SYNTAX + SYNTAX_MORE):
        try:
            compile(source, "<filter>", "eval")
        except SyntaxError as exc:
            table.append([source, f"{type(exc).__name__}: {exc}"])
        else:
            table.append([source, None])
    write("syntax.json", table)


def write(name, table):
    with open(os.path.join(TESTDATA, name), "w", encoding="utf-8") as fp:
        fp.write('{"names": %s, "cases": [\n' % json.dumps(NAMES.strip()))
        fp.write(",\n".join(map(json.dumps, table)))
        fp.write("\n]}\n")


if __name__ == "__main__":
    main()
