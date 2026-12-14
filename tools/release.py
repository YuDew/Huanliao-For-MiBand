#!/usr/bin/env python3
"""Release obfuscation transform for BandChat Lua chunks.

Raises the reverse-engineering bar for the public test build:
comments stripped, curated identifiers renamed, every string
literal (except huge embedded blobs, already transformed or
opaque hex) replaced by a decoder call over xor+base85 data,
key constants dispersed in the decoder prelude.

Honest limit: the watchface package and /data files are
extractable, and the decoder ships in the chunk, so this only
raises the bar -- it cannot make the app un-reverse-engineerable.

The transform is token-level and verified: re-lexing the output
must yield the same token sequence modulo renamed identifiers
and string literals decoding to the original bytes.
"""
import re

ALPHABET = ("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
            "abcdefghijklmnopqrstuvwxyz!#$%&()*+,-./:;<=>?@^_|")
assert len(ALPHABET) == 85 and "'" not in ALPHABET and '"' not in ALPHABET \
    and "\\" not in ALPHABET

# Key material, dispersed: the decoder combines three constants
# with the byte index; none of them is the key by itself.
K1, K2, K3 = 0x5A, 0xC3, 0x19

RENAME = {
    # chunk wiring (locals in the assembled chunk; globals in host
    # harnesses, renamed consistently in every chunk we emit)
    'native': '_n1', 'profile': '_n2', 'image': '_n3', 'BLE': '_n4',
    'P': '_n5', 'Session': '_n6', 'Chat': '_n7', 'Ime': '_n8',
    'APP_SHELL_SRC': '_n9', 'BANDCHAT_APP_MODE': '_na',
    'BANDCHAT_RELEASE': '_nb', 'BANDCHAT_VERSION': '_nc',
    'RELEASE': '_nd', 'VERSION': '_ne',
    # app state / flow
    'app': '_a1', 'transport': '_a2', 'client_session': '_a3',
    'chat_ep': '_a4', 'server_chat': '_a5', 'client_chat': '_a6',
    'adapter': '_a7', 'render': '_a8', 'protect': '_a9', 'go': '_aa',
    'boot_step': '_ab', 'boot_client': '_ac', 'run_step': '_ad',
    'next_step': '_ae', 'finish_step': '_af', 'diagnose': '_ag',
    'ensure_chat': '_ah', 'start_install': '_ai',
    'write_install_files': '_aj', 'send_inject': '_ak',
    'read_srv': '_al', 'read_app': '_am', 'old_registration': '_an',
    'auto_advance': '_ao', 'chat_hello_once': '_ap',
    'save_session': '_aq', 'save_friends': '_ar',
    'remember_friend': '_as', 'open_log_page': '_at',
    'boot_mark': '_au', 'boot_last': '_av', 'log_srv': '_aw',
    'check_alive': '_ax', 'send_notify': '_ay', 'stop_adv': '_az',
    'STEPS': '_b1', 'STEP_CODE': '_b2', 'CLIENT_PHASE': '_b3',
    'BTTOOL_LOG': '_b4', 'STOCK_OPAQUE': '_b5',
    'chat_store': '_b6', 'friends_store': '_b7',
    'session_store': '_b8', 'file_store': '_b9',
    'cycle_nickname': '_ba', 'client_devices': '_bb',
    'client_scan': '_bc', 'client_select': '_bd',
    'client_write': '_be', 'client_disconnect': '_bf',
    'render_sig': '_bg', 'render_maybe': '_bh', 'last_sig': '_bi',
    'show_error': '_bj', 'problem': '_bk', 'bubble': '_bl',
    'draw_time': '_bm', 'clock_text': '_bn', 'place': '_bo',
    'time_label': '_bt', 'screen_on': '_by', 'rx_text': '_c4', 'rx_hex': '_c5', 'peer_hex': '_c6',
    'chain_text': '_c7', 'send_op': '_c8', 'mw_words': '_c9',
    'mkdirs': '_ca', 'short': '_cb', 'split_chars': '_cc',
    'tail_chars': '_cd', 'bttool_first_display': '_ce',
    'p2b_tail_lines': '_cf', 's32': '_cg', 'update': '_ci', 'close': '_cj', 'visibility_changed': '_ck',
    'chat_tx': '_cl', 'SHELL_CRC': '_cm',
}

KEYWORDS = {
    'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for',
    'function', 'goto', 'if', 'in', 'local', 'nil', 'not', 'or',
    'repeat', 'return', 'then', 'true', 'until', 'while',
}

TOKEN_RE = re.compile(r"""
    (?P<ws>\s+)
  | (?P<comment>--\[(=*)\[.*?\]\3\]|--[^\n]*)
  | (?P<longstr>\[(=*)\[.*?\]\5\])
  | (?P<string>'(?:\\.|[^'\\\n])*'|"(?:\\.|[^"\\\n])*")
  | (?P<number>0[xX][0-9a-fA-F]+(?:\.[0-9a-fA-F]*)?(?:[pP][+-]?\d+)?
              |\d+(?:\.\d*)?(?:[eE][+-]?\d+)?|\.\d+(?:[eE][+-]?\d+)?)
  | (?P<name>[A-Za-z_][A-Za-z0-9_]*)
  | (?P<sym>\.\.\.|\.\.|==|~=|<=|>=|//|<<|>>|::|.)
""", re.VERBOSE | re.DOTALL)


def lex(src):
    toks, pos = [], 0
    for m in TOKEN_RE.finditer(src):
        assert m.start() == pos, (pos, src[pos:pos + 40])
        pos = m.end()
        kind = m.lastgroup
        toks.append((kind, m.group()))
    assert pos == len(src)
    return toks


_ESCAPES = {'a': 7, 'b': 8, 'f': 12, 'n': 10, 'r': 13, 't': 9,
            'v': 11, '\\': 92, "'": 39, '"': 34}


def string_bytes(tok):
    """Decode a Lua string token to its byte value."""
    if tok.startswith('['):
        eq = tok.index('[', 1)
        body = tok[eq + 1:-(eq)] if eq > 1 else tok[2:-2]
        if body.startswith('\n'):
            body = body[1:]
        elif body.startswith('\r\n'):
            body = body[2:]
        return body.encode('utf-8')
    body, out, i = tok[1:-1], bytearray(), 0
    while i < len(body):
        ch = body[i]
        if ch != '\\':
            out += ch.encode('utf-8')
            i += 1
            continue
        nxt = body[i + 1]
        if nxt in _ESCAPES:
            out.append(_ESCAPES[nxt]); i += 2
        elif nxt == '\n':
            out.append(10); i += 2
        elif nxt == 'x':
            out.append(int(body[i + 2:i + 4], 16)); i += 4
        elif nxt == 'u':
            j = body.index('}', i)
            out += chr(int(body[i + 3:j], 16)).encode('utf-8'); i = j + 1
        elif nxt == 'z':
            i += 2
            while i < len(body) and body[i] in ' \t\n\r\f\v':
                i += 1
        elif nxt.isdigit():
            j = i + 1
            while j < len(body) and j < i + 4 and body[j].isdigit():
                j += 1
            out.append(int(body[i + 1:j]) % 256); i = j
        else:
            raise ValueError('bad escape \\' + nxt)
    return bytes(out)


def _key_byte(i):
    return ((i * 73) + ((i >> 3) * 31) + (K1 ^ K2 ^ K3)) & 0xFF


def encode_bytes(data):
    x = bytes(b ^ _key_byte(i + 1) for i, b in enumerate(data))
    pad = (-len(x)) % 4
    x += b'\x84' * pad
    out = []
    for i in range(0, len(x), 4):
        v = int.from_bytes(x[i:i + 4], 'big')
        chars = []
        for _ in range(5):
            chars.append(ALPHABET[v % 85])
            v //= 85
        out.append(''.join(reversed(chars)))
    return ''.join(out) + ALPHABET[pad]


def decode_bytes(s):
    pad = ALPHABET.index(s[-1])
    body, out = s[:-1], bytearray()
    for i in range(0, len(body), 5):
        v = 0
        for ch in body[i:i + 5]:
            v = v * 85 + ALPHABET.index(ch)
        out += v.to_bytes(4, 'big')
    if pad:
        out = out[:-pad]
    return bytes(b ^ _key_byte(i + 1) for i, b in enumerate(out))


PRELUDE = (
    "local _d=(function()local A='" + ALPHABET + "'local R={}"
    "for i=1,#A do R[A:sub(i,i)]=i-1 end "
    "local x,y,z=" + str(K1) + "," + str(K2) + "," + str(K3) + " "
    "return function(s)local p=R[s:sub(-1)]local o={}local n=0 "
    "for i=1,#s-1,5 do local v=0 "
    "for j=0,4 do v=v*85+R[s:sub(i+j,i+j)]end "
    "for j=3,0,-1 do n=n+1 "
    "o[n]=string.char(((v>>(j*8))&255)~(((n*73)+((n>>3)*31)+(x~y~z))&255))end end "
    "local r=table.concat(o)if p>0 then r=r:sub(1,#r-p)end return r end end)()\n"
)

# Strings longer than this are embedded blobs (transformed shell,
# payload hex): already opaque, encoding them only bloats.
MAX_ENCODE = 20000




def _is_float(tok):
    low = tok.lower()
    if low.startswith('0x'):
        return '.' in tok or 'p' in low
    return '.' in tok or 'e' in low

def _is_table_key(sig, idx):
    """name at idx followed by '=': table key vs declaration/target.

    {k=1, j=2} keys must not rename; local a,b={} and a,b=1,2
    targets must. Scan backwards: the '{' that opened the current
    table depth means key; a same-depth local/for/statement
    boundary first means declaration or assignment.
    """
    if idx == 0 or sig[idx - 1][1] not in ('{', ',', ';'):
        return False
    if sig[idx - 1][1] == '{':
        return True
    depth = 0
    for j in range(idx - 2, -1, -1):
        tok = sig[j][1]
        if tok == '}':
            depth += 1
        elif tok == '{':
            if depth == 0:
                return True
            depth -= 1
        elif depth == 0 and tok in ('local', 'for', 'function', ';',
                                    'end', 'then', 'do', 'else',
                                    'repeat', 'return'):
            return False
    return False

def transform(src, prelude=True):
    toks = lex(src)
    sig = [(k, t) for k, t in toks if k not in ('ws', 'comment')]
    pieces = []
    prev = None
    for idx, (kind, tok) in enumerate(sig):
        nxt = sig[idx + 1] if idx + 1 < len(sig) else None
        if kind == 'name' and tok in RENAME:
            if prev and prev[1] in ('.', ':', '::'):
                pieces.append(tok)
            elif nxt and nxt[1] == '=' and _is_table_key(sig, idx):
                pieces.append(tok)
            else:
                pieces.append(RENAME[tok])
        elif kind in ('string', 'longstr'):
            data = string_bytes(tok)
            if not data or len(data) > MAX_ENCODE:
                pieces.append(tok)
            else:
                enc = "_d'" + encode_bytes(data) + "'"
                if prev and ((prev[0] == 'name' and prev[1] not in KEYWORDS)
                             or prev[1] in (')', ']', '}')):
                    enc = '(' + enc + ')'
                pieces.append(enc)
        elif kind == 'number' and not _is_float(tok):
            # Large constants (firmware addresses, colours) are
            # split as (a~b) so no address greps out of the chunk.
            try:
                val = int(tok, 0)
            except ValueError:
                val = 0
            if val > 0xFFFF:
                mask = (0x5A5A0000 + idx * 0x101) & 0xFFFFFFFF
                pieces.append('(%d~%d)' % (val ^ mask, mask))
            else:
                pieces.append(tok)
        else:
            pieces.append(tok)
        prev = (kind, tok)
    out = [PRELUDE] if prelude else []
    for i, piece in enumerate(pieces):
        if i:
            a, b = pieces[i - 1][-1], piece[0]
            if (a.isalnum() or a == '_') and (b.isalnum() or b == '_'):
                out.append(' ')
            elif a in '+-' and b == a:
                out.append(' ')
            elif a == '.' and (b == '.' or b.isdigit()):
                out.append(' ')
            elif a == '<' and b == '<':
                out.append(' ')
            elif a == '>' and b == '>':
                out.append(' ')
            elif a == '/' and b == '/':
                out.append(' ')
            elif a == '-' and b == '-':
                out.append(' ')
            elif a == '=' and b == '=':
                out.append(' ')
            elif a == '~' and b == '=':
                out.append(' ')
            elif a == ':' and b == ':':
                out.append(' ')
            elif a == '[' and b == '[':
                out.append(' ')
        out.append(piece)
    return ''.join(out) + '\n'


def verify(original, transformed):
    """Token-sequence equivalence modulo rename/string encoding."""
    a = [(k, t) for k, t in lex(original) if k not in ('ws', 'comment')]
    b = [(k, t) for k, t in lex(transformed) if k not in ('ws', 'comment')]
    # Strip the decoder prelude from b: it ends at the first token
    # sequence matching a[0] after the prelude's closing ')()'.
    pre = [(k, t) for k, t in lex(PRELUDE) if k not in ('ws', 'comment')]
    assert b[:len(pre)] == pre, 'prelude mismatch'
    b = b[len(pre):]
    i = j = 0
    while i < len(a):
        ka, ta = a[i]
        if ka in ('string', 'longstr'):
            data = string_bytes(ta)
            if not data or len(data) > MAX_ENCODE:
                assert b[j] == (ka, ta), (i, ta[:40], b[j])
                i += 1; j += 1
            else:
                # optional '(' wrap, then _d 'enc', optional ')'
                wrapped = b[j][1] == '('
                if wrapped:
                    j += 1
                assert b[j] == ('name', '_d'), (i, b[j])
                assert decode_bytes(string_bytes(b[j + 1][1]).decode()) == data, \
                    (i, ta[:40])
                j += 2
                if wrapped:
                    assert b[j][1] == ')'
                    j += 1
                i += 1
        elif ka == 'name' and ta in RENAME:
            prev = a[i - 1] if i else None
            nxt = a[i + 1] if i + 1 < len(a) else None
            if prev and prev[1] in ('.', ':', '::'):
                expect = ta
            elif nxt and nxt[1] == '=' and _is_table_key(a, i):
                expect = ta
            else:
                expect = RENAME[ta]
            assert b[j] == ('name', expect), (i, ta, b[j])
            i += 1; j += 1
        elif ka == 'number':
            try:
                val = int(ta, 0)
            except ValueError:
                val = 0
            if val > 0xFFFF and not _is_float(ta):
                assert b[j][1] == '(' and b[j + 2][1] == '~' \
                    and b[j + 4][1] == ')', (i, ta, b[j:j + 5])
                assert int(b[j + 1][1], 0) ^ int(b[j + 3][1], 0) == val
                j += 5
            else:
                assert b[j] == (ka, ta), (i, ta, b[j])
                j += 1
            i += 1
        else:
            assert b[j] == (ka, ta), (i, ta, b[j])
            i += 1; j += 1
    assert j == len(b), (j, len(b))
    return True


if __name__ == '__main__':
    import pathlib, sys
    for path in sys.argv[1:]:
        src = pathlib.Path(path).read_text()
        out = transform(src)
        verify(src, out)
        print(path, len(src.encode()), '->', len(out.encode()), 'verify ok')
