const P = (1n << 255n) - 19n;
const A24 = 121665n;

function modP(x: bigint) {
    const r = x % P;
    return r >= 0n ? r : r + P;
}

function addP(a: bigint, b: bigint) {
    return modP(a + b);
}

function subP(a: bigint, b: bigint) {
    return modP(a - b);
}

function mulP(a: bigint, b: bigint) {
    return modP(a * b);
}

function powP(base: bigint, exp: bigint) {
    let result = 1n;
    let b = modP(base);
    let e = exp;
    while (e > 0n) {
        if ((e & 1n) === 1n) {
            result = mulP(result, b);
        }
        b = mulP(b, b);
        e >>= 1n;
    }
    return result;
}

function invP(z: bigint) {
    return powP(z, P - 2n);
}

function decodeLittleEndian255(bytes: Uint8Array, maskHighBit = false) {
    let acc = 0n;
    for (let i = 0; i < 32; i++) {
        let byte = bytes[i];
        if (i === 31 && maskHighBit) {
            byte &= 0x7f;
        }
        acc |= BigInt(byte) << BigInt(8 * i);
    }
    return acc;
}

function encodeLittleEndian(value: bigint) {
    const out = new Uint8Array(32);
    let v = modP(value);
    for (let i = 0; i < 32; i++) {
        out[i] = Number(v & 0xffn);
        v >>= 8n;
    }
    return out;
}

function x25519ScalarMult(scalar: Uint8Array, uBytes: Uint8Array) {
    const clamped = new Uint8Array(scalar);
    clamped[0] &= 248;
    clamped[31] &= 127;
    clamped[31] |= 64;

    const k = decodeLittleEndian255(clamped, false);
    const u = decodeLittleEndian255(uBytes, true);

    let x2 = 1n;
    let z2 = 0n;
    let x3 = u;
    let z3 = 1n;
    let swap = 0n;

    for (let t = 254; t >= 0; t--) {
        const kt = (k >> BigInt(t)) & 1n;
        swap ^= kt;
        if (swap === 1n) {
            [x2, x3] = [x3, x2];
            [z2, z3] = [z3, z2];
        }
        swap = kt;

        const A = addP(x2, z2);
        const AA = mulP(A, A);
        const B = subP(x2, z2);
        const BB = mulP(B, B);
        const E = subP(AA, BB);
        const C = addP(x3, z3);
        const D = subP(x3, z3);
        const DA = mulP(D, A);
        const CB = mulP(C, B);

        const sum = addP(DA, CB);
        const diff = subP(DA, CB);
        x3 = mulP(sum, sum);
        z3 = mulP(u, mulP(diff, diff));
        x2 = mulP(AA, BB);
        z2 = mulP(E, addP(AA, mulP(A24, E)));
    }

    if (swap === 1n) {
        [x2, x3] = [x3, x2];
        [z2, z3] = [z3, z2];
    }

    return encodeLittleEndian(mulP(x2, invP(z2)));
}

export function base64ToBytes(input: string) {
    const trimmed = input.trim();
    if (!trimmed || trimmed.length % 4 !== 0) {
        return null;
    }
    if (!/^[A-Za-z0-9+/]+={0,2}$/.test(trimmed)) {
        return null;
    }
    try {
        const binary = atob(trimmed);
        const bytes = new Uint8Array(binary.length);
        for (let i = 0; i < binary.length; i++) {
            bytes[i] = binary.charCodeAt(i);
        }
        return bytes;
    } catch {
        return null;
    }
}

export function bytesToBase64(bytes: Uint8Array): string {
    let binary = '';
    for (const byte of bytes) {
        binary += String.fromCharCode(byte);
    }
    return btoa(binary);
}

export function deriveX25519PublicKey(privateKeyBase64: string): string {
    const privateBytes = base64ToBytes(privateKeyBase64);
    if (!privateBytes || privateBytes.length !== 32) {
        throw new Error('Private key must be a valid 32-byte Base64 value');
    }
    const basepoint = new Uint8Array(32);
    basepoint[0] = 9;
    return bytesToBase64(x25519ScalarMult(privateBytes, basepoint));
}

export function generatePrivateKey(): string {
    const bytes = new Uint8Array(32);
    crypto.getRandomValues(bytes);
    return bytesToBase64(bytes);
}

const SECRET_ALPHABET = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

export function generateSecretKey(length = 32): string {
    const chars: string[] = [];
    const limit = Math.floor(256 / SECRET_ALPHABET.length) * SECRET_ALPHABET.length;
    const buf = new Uint8Array(64);
    while (chars.length < length) {
        crypto.getRandomValues(buf);
        for (const byte of buf) {
            if (byte < limit) {
                chars.push(SECRET_ALPHABET[byte % SECRET_ALPHABET.length]);
                if (chars.length === length) {
                    break;
                }
            }
        }
    }
    return chars.join('');
}
