import type { PortForward, ProxyNetwork } from './types';
import { DEFAULT_DNS_DOMAIN, nextUid } from './defaults';

export function splitLines(text: string): string[] {
    const lines: string[] = [];
    for (const raw of text.split(/\r?\n/)) {
        const line = raw.trim();
        if (line.length > 0) {
            lines.push(line);
        }
    }
    return lines;
}

export function normalizeDnsName(value: string): string {
    let normalized = value.trim().toLowerCase();
    while (normalized.endsWith('.')) {
        normalized = normalized.slice(0, -1);
    }
    return normalized;
}

export function isDefaultDnsDomain(value: string): boolean {
    return normalizeDnsName(value) === normalizeDnsName(DEFAULT_DNS_DOMAIN);
}

export function formatProxyNetwork(proxy: ProxyNetwork): string {
    return proxy.mappedCidr ? `${proxy.cidr}->${proxy.mappedCidr}` : proxy.cidr;
}

export function parseProxyNetwork(line: string): ProxyNetwork {
    const parts = line.split('->').map(part => part.trim());
    return {
        uid: nextUid('proxy'),
        cidr: parts[0] ?? '',
        mappedCidr: parts[1] ?? '',
        allow: []
    };
}

export function formatPortForward(forward: PortForward): string {
    return `${forward.protocol}://${forward.bindAddress}/${forward.destinationAddress}`;
}

export function parsePortForward(line: string): PortForward | null {
    const match = /^(tcp|udp):\/\/([^/]+)\/([^/]+)$/.exec(line.trim());
    if (!match) {
        return null;
    }
    return {
        protocol: match[1] as 'tcp' | 'udp',
        bindAddress: match[2],
        destinationAddress: match[3]
    };
}

export function isValidNodeUrl(value: string): boolean {
    const trimmed = value.trim();
    if (!trimmed || /\s/.test(trimmed)) {
        return false;
    }
    if (/^[A-Za-z][A-Za-z0-9+.-]*:\/\/[^/?#]*:0+(?=[/?#]|$)/.test(trimmed)) {
        return false;
    }
    try {
        const url = new URL(trimmed);
        if (!url.protocol || !url.hostname || url.hash) {
            return false;
        }
        const scheme = url.protocol.slice(0, -1).toLowerCase();
        if (url.port) {
            const portNum = Number(url.port);
            return Number.isInteger(portNum) && portNum >= 1 && portNum <= 65535;
        }
        return scheme === 'http' || scheme === 'https' || scheme === 'ws' || scheme === 'wss';
    } catch {
        return false;
    }
}
