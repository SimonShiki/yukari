import styles from './GuideDiagram.module.css';

interface SubnetForwardingDiagramProps {
    locale?: 'en' | 'zh';
}

const COPY = {
    en: {
        aria: 'Traffic flow from a remote laptop through Yukari and a home gateway PC to local LAN devices',
        remoteTitle: 'Remote laptop',
        tunnel: 'Yukari tunnel',
        lanGroup: 'Home LAN (192.168.1.0/24)',
        gatewayTitle: 'Home gateway PC',
        gatewaySub: 'Subnet Proxy: 192.168.1.0/24',
        router: 'Home router',
        nas: 'Home NAS',
        printer: 'LAN printer'
    },
    zh: {
        aria: '外出笔记本经由 Yukari 隧道和家中网关设备访问家庭局域网设备的流量路径',
        remoteTitle: '外出笔记本',
        tunnel: 'Yukari 隧道',
        lanGroup: '家庭局域网（192.168.1.0/24）',
        gatewayTitle: '家中网关设备',
        gatewaySub: '子网代理：192.168.1.0/24',
        router: '家用路由器',
        nas: '家中 NAS',
        printer: '局域网打印机'
    }
} as const;

export function SubnetForwardingDiagram(props: SubnetForwardingDiagramProps) {
    const t = () => COPY[props.locale ?? 'en'];

    return (
        <figure class={styles.figure}>
            <svg class={styles.svg} viewBox="0 0 720 270" fill="none" role="img" aria-label={t().aria}>
                <defs>
                    <marker
                        id="sf-arrow-primary"
                        viewBox="0 0 10 10"
                        refX="8"
                        refY="5"
                        markerWidth="6"
                        markerHeight="6"
                        orient="auto"
                    >
                        <path d="M 1 1.5 L 8.5 5 L 1 8.5 z" fill="var(--md-sys-color-primary)" />
                    </marker>
                    <marker
                        id="sf-arrow-lan"
                        viewBox="0 0 10 10"
                        refX="8"
                        refY="5"
                        markerWidth="6"
                        markerHeight="6"
                        orient="auto"
                    >
                        <path d="M 1 1.5 L 8.5 5 L 1 8.5 z" fill="var(--md-sys-color-outline)" />
                    </marker>
                </defs>

                {/* Remote laptop */}
                <rect x="16" y="102" width="144" height="72" rx="12" class={styles.nodePrimary} />
                <text x="88" y="132" text-anchor="middle" class={styles.titlePrimary}>
                    {t().remoteTitle}
                </text>
                <text x="88" y="154" text-anchor="middle" class={styles.monoPrimary}>
                    10.126.126.2
                </text>

                {/* Yukari tunnel arrow */}
                <line
                    x1="160"
                    y1="138"
                    x2="262"
                    y2="138"
                    class={styles.tunnelLine}
                    marker-end="url(#sf-arrow-primary)"
                />
                <rect x="168" y="106" width="88" height="24" rx="12" class={styles.pill} />
                <text x="212" y="122" text-anchor="middle" class={styles.pillText}>
                    {t().tunnel}
                </text>

                {/* Home LAN group */}
                <rect x="256" y="18" width="448" height="234" rx="14" class={styles.groupBox} />
                <text x="274" y="42" class={styles.groupLabel}>
                    {t().lanGroup}
                </text>

                {/* Home gateway PC */}
                <rect x="270" y="96" width="194" height="84" rx="12" class={styles.nodePrimary} />
                <text x="367" y="124" text-anchor="middle" class={styles.titlePrimary}>
                    {t().gatewayTitle}
                </text>
                <text x="367" y="145" text-anchor="middle" class={styles.monoPrimary}>
                    10.126.126.1
                </text>
                <text x="367" y="165" text-anchor="middle" class={styles.caption}>
                    {t().gatewaySub}
                </text>

                {/* Branches to LAN devices */}
                <path
                    d="M 464 138 L 494 138 L 494 82 L 526 82"
                    class={styles.lanLine}
                    marker-end="url(#sf-arrow-lan)"
                />
                <line
                    x1="464"
                    y1="138"
                    x2="526"
                    y2="138"
                    class={styles.lanLine}
                    marker-end="url(#sf-arrow-lan)"
                />
                <path
                    d="M 464 138 L 494 138 L 494 198 L 526 198"
                    class={styles.lanLine}
                    marker-end="url(#sf-arrow-lan)"
                />

                {/* Home router */}
                <rect x="532" y="56" width="154" height="50" rx="10" class={styles.nodeCard} />
                <text x="609" y="77" text-anchor="middle" class={styles.title}>
                    {t().router}
                </text>
                <text x="609" y="95" text-anchor="middle" class={styles.mono}>
                    192.168.1.1
                </text>

                {/* Home NAS */}
                <rect x="532" y="114" width="154" height="50" rx="10" class={styles.nodeCard} />
                <text x="609" y="135" text-anchor="middle" class={styles.title}>
                    {t().nas}
                </text>
                <text x="609" y="153" text-anchor="middle" class={styles.mono}>
                    192.168.1.50
                </text>

                {/* LAN printer */}
                <rect x="532" y="172" width="154" height="50" rx="10" class={styles.nodeCard} />
                <text x="609" y="193" text-anchor="middle" class={styles.title}>
                    {t().printer}
                </text>
                <text x="609" y="211" text-anchor="middle" class={styles.mono}>
                    192.168.1.80
                </text>
            </svg>
        </figure>
    );
}
