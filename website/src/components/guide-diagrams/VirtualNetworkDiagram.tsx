import styles from './GuideDiagram.module.css';

interface VirtualNetworkDiagramProps {
    locale?: 'en' | 'zh';
}

const COPY = {
    en: {
        aria: 'Two devices in different home Wi-Fi networks connected through an encrypted Yukari virtual network',
        wifiA: 'Home Wi-Fi A',
        wifiB: 'Home Wi-Fi B',
        deviceA: 'Your laptop',
        deviceB: "Friend's PC",
        tunnel: 'Encrypted Yukari link',
        sharedTitle: 'Shared node',
        sharedNote: 'Introduces peers or relays if direct link is blocked'
    },
    zh: {
        aria: '两台位于不同家庭 Wi-Fi 的设备通过 Yukari 加密虚拟网络连接',
        wifiA: '家庭 Wi-Fi A',
        wifiB: '家庭 Wi-Fi B',
        deviceA: '你的笔记本',
        deviceB: '朋友的台式机',
        tunnel: 'Yukari 加密隧道',
        sharedTitle: '共享节点',
        sharedNote: '协助建立连接，无法直连时负责中继'
    }
} as const;

export function VirtualNetworkDiagram(props: VirtualNetworkDiagramProps) {
    const t = () => COPY[props.locale ?? 'en'];

    return (
        <figure class={styles.figure}>
            <svg class={styles.svg} viewBox="0 0 700 260" fill="none" role="img" aria-label={t().aria}>
                <defs>
                    <marker
                        id="vn-arrow-primary"
                        viewBox="0 0 10 10"
                        refX="8"
                        refY="5"
                        markerWidth="6"
                        markerHeight="6"
                        orient="auto-start-reverse"
                    >
                        <path d="M 1 1.5 L 8.5 5 L 1 8.5 z" fill="var(--md-sys-color-primary)" />
                    </marker>
                </defs>

                {/* Home Wi-Fi A */}
                <rect x="20" y="20" width="205" height="128" rx="14" class={styles.groupBox} />
                <text x="36" y="44" class={styles.groupLabel}>
                    {t().wifiA}
                </text>
                <rect x="36" y="58" width="173" height="72" rx="12" class={styles.nodePrimary} />
                <text x="122.5" y="88" text-anchor="middle" class={styles.titlePrimary}>
                    {t().deviceA}
                </text>
                <text x="122.5" y="110" text-anchor="middle" class={styles.monoPrimary}>
                    10.126.126.1
                </text>

                {/* Home Wi-Fi B */}
                <rect x="475" y="20" width="205" height="128" rx="14" class={styles.groupBox} />
                <text x="491" y="44" class={styles.groupLabel}>
                    {t().wifiB}
                </text>
                <rect x="491" y="58" width="173" height="72" rx="12" class={styles.nodePrimary} />
                <text x="577.5" y="88" text-anchor="middle" class={styles.titlePrimary}>
                    {t().deviceB}
                </text>
                <text x="577.5" y="110" text-anchor="middle" class={styles.monoPrimary}>
                    10.126.126.2
                </text>

                {/* Direct encrypted tunnel */}
                <line
                    x1="215"
                    y1="94"
                    x2="485"
                    y2="94"
                    class={styles.tunnelLine}
                    marker-start="url(#vn-arrow-primary)"
                    marker-end="url(#vn-arrow-primary)"
                />
                <rect x="268" y="79" width="164" height="30" rx="15" class={styles.pill} />
                <text x="350" y="98" text-anchor="middle" class={styles.pillText}>
                    {t().tunnel}
                </text>

                {/* Shared node helper connections */}
                <path d="M 122.5 130 C 122.5 190, 200 206, 250 206" class={styles.helperLine} />
                <path d="M 577.5 130 C 577.5 190, 500 206, 450 206" class={styles.helperLine} />

                {/* Shared node box */}
                <rect x="250" y="176" width="200" height="60" rx="12" class={styles.nodeMuted} />
                <text x="350" y="201" text-anchor="middle" class={styles.title}>
                    {t().sharedTitle}
                </text>
                <text x="350" y="221" text-anchor="middle" class={styles.caption}>
                    {t().sharedNote}
                </text>
            </svg>
        </figure>
    );
}
