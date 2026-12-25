#!/usr/bin/env python3
"""Make Godot's source ready for this game's own export templates.

    python3 tools/engine/patch.py path/to/godot-source

The stock engine keeps the key for encrypted packs as 32 plain bytes in the program, where a
scanner finds it in a second. Here the key is never in the program as such: each byte is put
together, at the moment it is needed, out of two tables filled with noise. The tables, their
sizes and the steps through them come from the key itself, so they differ with every key.

(What runs on somebody's machine can in the end be read there. This makes it slow work.)"""
import os
import sys

BUILDER = '''def encryption_key_builder(target, source, env):
    import hashlib

    src = source[0].read() or "0" * 64
    try:
        key = bytes.fromhex(src)
        if len(key) != 32:
            raise ValueError
    except ValueError:
        methods.print_error("Invalid AES256 encryption key, not 64 hexadecimal characters.")
        raise

    def noise(n, salt):
        out = b""
        while len(out) < n:
            out += hashlib.sha256(key + salt + len(out).to_bytes(4, "big")).digest()
        return bytearray(out[:n])

    pick = noise(16, b"pick")
    primes = [211, 223, 227, 229, 233, 239, 241, 251]
    na, nb = primes[pick[0] % 8], primes[pick[1] % 8]
    sa, oa = 7 + pick[2] % 90, pick[3] % na
    sb, ob = 7 + pick[4] % 90, pick[5] % nb
    mul, add = pick[6] | 1, pick[7]
    a, b = noise(na, b"a"), noise(nb, b"b")
    for i in range(32):
        a[(i * sa + oa) % na] = key[i] ^ b[(i * sb + ob) % nb] ^ ((i * mul + add) & 255)

    with methods.generated_wrapper(str(target[0])) as file:
        file.write(
            f"""\\
#include "core/object/script_language.h"

static const volatile uint8_t noise_a[{na}] = {{
	{methods.format_buffer(bytes(a), 1)}
}};
static const volatile uint8_t noise_b[{nb}] = {{
	{methods.format_buffer(bytes(b), 1)}
}};

uint8_t ScriptKey::operator[](int i) const {{
	return noise_a[(i * {sa} + {oa}) % {na}] ^ noise_b[(i * {sb} + {ob}) % {nb}] ^ uint8_t(i * {mul} + {add});
}}

const ScriptKey script_encryption_key;"""
        )


'''


def main():
    root = sys.argv[1]
    p = os.path.join(root, "core", "core_builders.py")
    s = open(p, encoding="utf-8").read()
    a = s.index("def encryption_key_builder(")
    b = s.index("def make_certs_header(")
    open(p, "w", encoding="utf-8").write(s[:a] + BUILDER + s[b:])

    p = os.path.join(root, "core", "object", "script_language.h")
    s = open(p, encoding="utf-8").read()
    old = "extern uint8_t script_encryption_key[32];"
    assert s.count(old) == 1, "the engine keeps its key elsewhere now"
    new = "struct ScriptKey {\n\tuint8_t operator[](int i) const;\n\tScriptKey() {}\n};\nextern const ScriptKey script_encryption_key;"
    open(p, "w", encoding="utf-8").write(s.replace(old, new))
    print("engine patched")


main()
