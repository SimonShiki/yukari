import { parse as parseToml } from 'smol-toml';
import { base64ToBytes } from './crypto';
import { MAX_STATIC_DNS_ZONES } from './defaults';
import { isValidNodeUrl, normalizeDnsName, parsePortForward, parseProxyNetwork, splitLines } from './lineFormats';
import type { DnsRecordType, DnsZone, ValidationError } from './types';

function err(key: ValidationError['key'], params?: Record<string, string>): ValidationError {
    return params ? { key, params } : { key };
}

export function parseIpv4ToUint32(ip: string): number | null {
    const parts = ip.split('.');
    if (parts.length !== 4) {
        return null;
    }
    let acc = 0;
    for (const part of parts) {
        if (!/^\d{1,3}$/.test(part)) {
            return null;
        }
        if (part.length > 1 && part.startsWith('0')) {
            return null;
        }
        const n = Number(part);
        if (n < 0 || n > 255) {
            return null;
        }
        acc = acc * 256 + n;
    }
    return acc >>> 0;
}

export function parseIpv6ToBigInt(rawIp: string): bigint | null {
    const ip = rawIp;
    const zoneIndex = ip.indexOf('%');
    if (zoneIndex !== -1) {
        return null;
    }
    if (!ip || ip.includes(':::')) {
        return null;
    }

    const doubleColonParts = ip.split('::');
    if (doubleColonParts.length > 2) {
        return null;
    }

    const parseGroups = (segment: string, allowIpv4Tail: boolean): number[] | null => {
        if (!segment) {
            return [];
        }
        const tokens = segment.split(':');
        const groups: number[] = [];
        for (let i = 0; i < tokens.length; i++) {
            const token = tokens[i];
            if (allowIpv4Tail && i === tokens.length - 1 && token.includes('.')) {
                const v4 = parseIpv4ToUint32(token);
                if (v4 === null) {
                    return null;
                }
                groups.push((v4 >>> 16) & 0xffff, v4 & 0xffff);
            } else {
                if (!/^[0-9a-fA-F]{1,4}$/.test(token)) {
                    return null;
                }
                groups.push(Number.parseInt(token, 16));
            }
        }
        return groups;
    };

    let allGroups: number[];
    if (doubleColonParts.length === 2) {
        const left = parseGroups(doubleColonParts[0], false);
        const right = parseGroups(doubleColonParts[1], true);
        if (!left || !right) {
            return null;
        }
        const missing = 8 - (left.length + right.length);
        if (missing < 1) {
            return null;
        }
        allGroups = [...left, ...Array<number>(missing).fill(0), ...right];
    } else {
        const groups = parseGroups(ip, true);
        if (!groups || groups.length !== 8) {
            return null;
        }
        allGroups = groups;
    }

    let acc = 0n;
    for (const g of allGroups) {
        acc = (acc << 16n) | BigInt(g);
    }
    return acc;
}

export function isValidIp(value: string): boolean {
    return parseIpv4ToUint32(value) !== null || parseIpv6ToBigInt(value) !== null;
}

function ipv4NetworkPrefix(value: string): number | null {
    const parts = value.split('/');
    if (parts.length !== 2) {
        return null;
    }
    const bits = parseIpv4ToUint32(parts[0]);
    if (bits === null || !/^\d+$/.test(parts[1])) {
        return null;
    }
    const prefix = Number(parts[1]);
    if (prefix < 0 || prefix > 32) {
        return null;
    }
    const hostBits = prefix === 0 ? 0xffffffff : prefix === 32 ? 0 : ((1 << (32 - prefix)) - 1) >>> 0;
    return (bits & hostBits) === 0 ? prefix : null;
}

function ipv6NetworkPrefix(value: string): number | null {
    const parts = value.split('/');
    if (parts.length !== 2) {
        return null;
    }
    const bits = parseIpv6ToBigInt(parts[0]);
    if (bits === null || !/^\d+$/.test(parts[1])) {
        return null;
    }
    const prefix = Number(parts[1]);
    if (prefix < 0 || prefix > 128) {
        return null;
    }
    const shift = BigInt(128 - prefix);
    return (bits >> shift) << shift === bits ? prefix : null;
}

const HOSTNAME_PATTERN = /^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*\.?$/;
const DNS_OWNER_LABEL_PATTERN = /^[A-Za-z0-9_]([A-Za-z0-9_-]*[A-Za-z0-9_])?$/;

export function validateNetworkName(value: string): ValidationError | null {
    return value.trim().length === 0 ? err('networkEmpty') : null;
}

export function validateHostname(value: string): ValidationError | null {
    return value.trim().length > 32 ? err('hostnameLength') : null;
}

export function validateIpv4Cidr(value: string): ValidationError | null {
    if (!value) {
        return null;
    }
    const parts = value.split('/');
    if (parts.length === 2 && parseIpv4ToUint32(parts[0]) !== null && /^\d+$/.test(parts[1])) {
        const prefix = Number(parts[1]);
        if (prefix >= 0 && prefix <= 32) {
            return null;
        }
    }
    return err('ipv4Cidr');
}

export function validateIpv6Cidr(value: string): ValidationError | null {
    if (!value) {
        return null;
    }
    const parts = value.split('/');
    if (parts.length === 2 && parseIpv6ToBigInt(parts[0]) !== null && /^\d+$/.test(parts[1])) {
        const prefix = Number(parts[1]);
        if (prefix >= 0 && prefix <= 128) {
            return null;
        }
    }
    return err('ipv6Cidr');
}

export function validateIpv4Network(value: string): ValidationError | null {
    return ipv4NetworkPrefix(value) === null ? err('ipv4Network', { value }) : null;
}

export function validateIpv6Network(value: string): ValidationError | null {
    return ipv6NetworkPrefix(value) === null ? err('ipv6Network', { value }) : null;
}

export function validateDhcpIpv4Cidr(value: string): ValidationError | null {
    if (!value) {
        return null;
    }
    const prefix = ipv4NetworkPrefix(value);
    if (prefix === null) {
        return err('ipv4Network', { value });
    }
    return prefix <= 30 ? null : err('dhcpIpv4Cidr');
}

export function validateDhcpIpv6Cidr(value: string): ValidationError | null {
    if (!value) {
        return null;
    }
    const prefix = ipv6NetworkPrefix(value);
    if (prefix === null) {
        return err('ipv6Network', { value });
    }
    return prefix <= 126 ? null : err('dhcpIpv6Cidr');
}

export function validateIntRange(value: string, label: string, min: number, max: number): ValidationError | null {
    const trimmed = value.trim();
    if (!/^-?\d+$/.test(trimmed)) {
        return err('range', { label, min: String(min), max: String(max) });
    }
    const num = Number(trimmed);
    if (!Number.isSafeInteger(num) || num < min || num > max) {
        return err('range', { label, min: String(min), max: String(max) });
    }
    return null;
}

export function validateOptionalIntRange(
    value: string,
    label: string,
    min: number,
    max: number
): ValidationError | null {
    return value.trim().length === 0 ? null : validateIntRange(value, label, min, max);
}

export function validatePort(value: string, portLabel = 'Port', allowZero = false): ValidationError | null {
    return validateIntRange(value, portLabel, allowZero ? 0 : 1, 65535);
}

export function validateHost(value: string): ValidationError | null {
    const host = value.trim();
    if (!host) {
        return err('hostEmpty');
    }
    if (!isValidIp(host) && !HOSTNAME_PATTERN.test(host)) {
        return err('host');
    }
    return null;
}

export function isValidDnsZoneText(value: string): boolean {
    const text = value.trim();
    const name = normalizeDnsName(text);
    if (!name || name.length > 253 || !HOSTNAME_PATTERN.test(text)) {
        return false;
    }
    return name.split('.').every(label => label.length <= 63);
}

export function validateDnsZone(value: string): ValidationError | null {
    return isValidDnsZoneText(value) ? null : err('dns');
}

export function validateDnsOrigin(value: string, existingOrigins: readonly string[] = []): ValidationError | null {
    const origin = value.trim();
    if (!origin) {
        return err('dnsOriginEmpty');
    }
    if (!isValidDnsZoneText(origin)) {
        return err('dns');
    }
    if (existingOrigins.length >= MAX_STATIC_DNS_ZONES) {
        return err('dnsZoneLimit');
    }
    const normalized = normalizeDnsName(origin);
    if (existingOrigins.some(existing => normalizeDnsName(existing) === normalized)) {
        return err('dnsOriginExists');
    }
    return null;
}

export function validateDnsRecordName(value: string): ValidationError | null {
    const name = value.trim();
    if (!name) {
        return err('dnsRecordNameEmpty');
    }
    if (name === '@' || name === '*') {
        return null;
    }
    if (name === '*.') {
        return err('dnsRecordName');
    }
    const trimmed = name.endsWith('.') ? name.slice(0, -1) : name;
    if (!trimmed || trimmed.length > 253) {
        return err('dnsRecordName');
    }
    const labels = trimmed.split('.');
    for (let i = 0; i < labels.length; i++) {
        const label = labels[i];
        if (!label || label.length > 63) {
            return err('dnsRecordName');
        }
        if (i === 0 && label === '*') {
            continue;
        }
        if (!DNS_OWNER_LABEL_PATTERN.test(label)) {
            return err('dnsRecordName');
        }
    }
    return null;
}

function validDnsRdata(value: string, type: DnsRecordType): boolean {
    const dnsName = (text: string) => text === '.' || isValidDnsZoneText(text);
    const numberCheck = (text: string, max = 4294967295) => {
        if (!/^\d+$/.test(text)) {
            return false;
        }
        const parsed = Number(text);
        return parsed >= 0 && parsed <= max;
    };
    const txtStrings = () => {
        if (!/^(?:"(?:[^"\\]|\\.)*"\s*)+$/.test(value)) {
            return false;
        }
        const encoder = new TextEncoder();
        const pattern = /"((?:[^"\\]|\\.)*)"/g;
        for (const match of value.matchAll(pattern)) {
            if (encoder.encode(match[1]).length > 255) {
                return false;
            }
        }
        return true;
    };

    const fields = value.split(/\s+/);
    switch (type) {
        case 'ANAME':
        case 'CNAME':
        case 'NS':
        case 'PTR':
            return dnsName(value);
        case 'MX':
            return fields.length === 2 && numberCheck(fields[0], 65535) && dnsName(fields[1]);
        case 'SRV':
            return fields.length === 4 && fields.slice(0, 3).every(f => numberCheck(f, 65535)) && dnsName(fields[3]);
        case 'TXT':
            return txtStrings();
        case 'SOA':
            return (
                fields.length === 7 &&
                dnsName(fields[0]) &&
                dnsName(fields[1]) &&
                fields.slice(2).every(f => numberCheck(f))
            );
        default:
            return true;
    }
}

export function validateDnsRecordValue(value: string, type: DnsRecordType): ValidationError | null {
    const trimmed = value.trim();
    if (!trimmed) {
        return err('dnsRecordValueEmpty');
    }
    if (type === 'A') {
        return parseIpv4ToUint32(trimmed) === null ? err('dnsRecordIpv4') : null;
    }
    if (type === 'AAAA') {
        return parseIpv6ToBigInt(trimmed) === null ? err('dnsRecordIpv6') : null;
    }
    return validDnsRdata(trimmed, type) ? null : err('dns');
}

export function validateDnsTtl(value: string, ttlLabel = 'TTL'): ValidationError | null {
    return validateOptionalIntRange(value, ttlLabel, 0, 2147483647);
}

export function validateNodeUrl(value: string): ValidationError | null {
    const trimmed = value.trim();
    if (!isValidNodeUrl(trimmed)) {
        return err('nodeUrl');
    }
    try {
        const url = new URL(trimmed);
        const host =
            url.hostname.startsWith('[') && url.hostname.endsWith(']') ? url.hostname.slice(1, -1) : url.hostname;
        return validateHost(host);
    } catch {
        return err('nodeUrl');
    }
}

export function validateSocks5Proxy(value: string): ValidationError | null {
    if (!value) {
        return null;
    }
    try {
        const url = new URL(value);
        const host =
            url.hostname.startsWith('[') && url.hostname.endsWith(']') ? url.hostname.slice(1, -1) : url.hostname;
        if (url.protocol !== 'socks5:' || validateHost(host) !== null || !url.port || validatePort(url.port) !== null) {
            return err('socks5');
        }
        return null;
    } catch {
        return err('socks5');
    }
}

export function validateLines(
    value: string,
    validateLine: (line: string) => ValidationError | null
): ValidationError | null {
    for (const line of splitLines(value)) {
        const error = validateLine(line);
        if (error !== null) {
            return error;
        }
    }
    return null;
}

export function validateStunServer(value: string): ValidationError | null {
    try {
        const url = new URL(`stun://${value}`);
        const host =
            url.hostname.startsWith('[') && url.hostname.endsWith(']') ? url.hostname.slice(1, -1) : url.hostname;
        if (
            (url.pathname && url.pathname !== '/') ||
            url.search ||
            url.hash ||
            url.username ||
            url.password ||
            validateHost(host) !== null ||
            (url.port && validatePort(url.port) !== null)
        ) {
            return err('stun', { value });
        }
        return null;
    } catch {
        return err('stun', { value });
    }
}

export function validateIp(value: string): ValidationError | null {
    return isValidIp(value) ? null : err('ip', { value });
}

export function validateProxyNetwork(value: string): ValidationError | null {
    const proxy = parseProxyNetwork(value);
    const cidrPrefix = ipv4NetworkPrefix(proxy.cidr);
    if (cidrPrefix === null) {
        return err('ipv4Network', { value: proxy.cidr });
    }
    if (!proxy.mappedCidr) {
        return null;
    }
    const mappedPrefix = ipv4NetworkPrefix(proxy.mappedCidr);
    if (mappedPrefix === null) {
        return err('ipv4Network', { value: proxy.mappedCidr });
    }
    return mappedPrefix === cidrPrefix ? null : err('mappedNetwork', { value });
}

export function validateSocketAddress(value: string): ValidationError | null {
    const match = /^\[([^\]]+)\]:(\d+)$|^([^:[\]]+):(\d+)$/.exec(value.trim());
    if (!match) {
        return err('socket');
    }
    const isV6Bracket = Boolean(match[1]);
    const host = match[1] ?? match[3] ?? '';
    const port = match[2] ?? match[4] ?? '';
    const validAddr = isV6Bracket ? parseIpv6ToBigInt(host) !== null : parseIpv4ToUint32(host) !== null;
    if (!validAddr || validatePort(port) !== null) {
        return err('socket');
    }
    return null;
}

export function validateOptionalSocketAddress(value: string): ValidationError | null {
    return value.trim().length === 0 ? null : validateSocketAddress(value);
}

export function validatePortForward(value: string): ValidationError | null {
    const forward = parsePortForward(value);
    if (
        forward === null ||
        validateSocketAddress(forward.bindAddress) !== null ||
        validateSocketAddress(forward.destinationAddress) !== null
    ) {
        return err('portForward', { value });
    }
    return null;
}

export function validatePortRange(value: string): ValidationError | null {
    const parts = value.split('-');
    if (parts.length > 2) {
        return err('portRange', { value });
    }
    const nums = parts.map(p => (/^\d+$/.test(p) ? Number(p) : Number.NaN));
    if (nums.some(n => !Number.isInteger(n) || n < 1 || n > 65535) || nums[0] > nums[nums.length - 1]) {
        return err('portRange', { value });
    }
    return null;
}

export function validatePrivateKey(value: string): ValidationError | null {
    if (!value) {
        return null;
    }
    const bytes = base64ToBytes(value);
    return bytes && bytes.length === 32 ? null : err('privateKey');
}

export function validateAclToml(value: string): ValidationError | null {
    const trimmed = value.trim();
    if (!trimmed) {
        return null;
    }
    try {
        const parsed = parseToml(trimmed);
        if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
            return err('aclToml');
        }
        return null;
    } catch {
        return err('aclToml');
    }
}

export function validateDnsZones(zones: readonly DnsZone[]): ValidationError | null {
    if (zones.length > MAX_STATIC_DNS_ZONES) {
        return err('dnsZoneLimit');
    }
    const seen: string[] = [];
    for (const zone of zones) {
        const originError = validateDnsOrigin(zone.origin, seen);
        if (originError !== null) {
            return originError;
        }
        seen.push(zone.origin);
        const zoneTtlError = validateDnsTtl(zone.ttl);
        if (zoneTtlError !== null) {
            return zoneTtlError;
        }
        for (const record of zone.records) {
            const nameError = validateDnsRecordName(record.name);
            if (nameError !== null) {
                return nameError;
            }
            const valueError = validateDnsRecordValue(record.value, record.type);
            if (valueError !== null) {
                return valueError;
            }
            const recordTtlError = validateDnsTtl(record.ttl);
            if (recordTtlError !== null) {
                return recordTtlError;
            }
        }
    }
    return null;
}
