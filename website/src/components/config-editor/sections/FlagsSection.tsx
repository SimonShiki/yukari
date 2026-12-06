import { Show } from 'solid-js';
import IconComputerLine from '~icons/ri/computer-line';
import IconFlagLine from '~icons/ri/flag-line';
import IconFlashlightLine from '~icons/ri/flashlight-line';
import IconGlobalLine from '~icons/ri/global-line';
import IconLockLine from '~icons/ri/lock-line';
import IconMagicLine from '~icons/ri/magic-line';
import IconShieldLine from '~icons/ri/shield-line';
import IconSpeedUpLine from '~icons/ri/speed-up-line';
import { DEFAULT_DNS_DOMAIN } from '../../../config-editor/model/defaults';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';

export function FlagsSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors, setDnsDomain } = controller;

    const magicDnsConflict = () => !state.flags.acceptDns && state.flags.noTun;

    return (
        <Section
            sectionId="sec-flags"
            title={strings().advanced.flagsTitle}
            description={strings().advanced.flagsDescription}
            icon={<IconFlagLine />}
        >
            <Switch
                id="et-enable-encryption"
                icon={<IconLockLine />}
                title={strings().advanced.enableEncryption}
                subtitle={() => strings().advanced.enableEncryptionSubtitle}
                checked={() => state.flags.enableEncryption}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.enableEncryption = checked;
                    })
                }
            />
            <Switch
                id="et-enable-ipv6"
                icon={<IconGlobalLine />}
                title={strings().advanced.enableIpv6}
                subtitle={() => strings().advanced.enableIpv6Subtitle}
                checked={() => state.flags.enableIpv6}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.enableIpv6 = checked;
                    })
                }
            />
            <Switch
                id="et-latency-first"
                icon={<IconSpeedUpLine />}
                title={strings().advanced.latencyFirst}
                subtitle={() => strings().advanced.latencyFirstSubtitle}
                checked={() => state.flags.latencyFirst}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.latencyFirst = checked;
                    })
                }
            />
            <Switch
                id="et-multi-thread"
                icon={<IconComputerLine />}
                title={strings().advanced.multiThread}
                subtitle={() => strings().advanced.multiThreadSubtitle}
                checked={() => state.flags.multiThread}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.multiThread = checked;
                    })
                }
            />
            <Switch
                id="et-kcp-proxy"
                icon={<IconFlashlightLine />}
                title={strings().advanced.kcpProxy}
                subtitle={() => strings().advanced.kcpProxySubtitle}
                checked={() => state.flags.enableKcpProxy}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.enableKcpProxy = checked;
                    })
                }
            />
            <Switch
                id="et-disable-kcp-input"
                icon={<IconFlashlightLine />}
                title={strings().advanced.disableKcpInput}
                subtitle={() => strings().advanced.disableKcpInputSubtitle}
                checked={() => state.flags.disableKcpInput}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableKcpInput = checked;
                    })
                }
            />
            <Switch
                id="et-quic-proxy"
                icon={<IconFlashlightLine />}
                title={strings().advanced.quicProxy}
                subtitle={() => strings().advanced.quicProxySubtitle}
                checked={() => state.flags.enableQuicProxy}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.enableQuicProxy = checked;
                    })
                }
            />
            <Switch
                id="et-disable-quic-input"
                icon={<IconFlashlightLine />}
                title={strings().advanced.disableQuicInput}
                subtitle={() => strings().advanced.disableQuicInputSubtitle}
                checked={() => state.flags.disableQuicInput}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.disableQuicInput = checked;
                    })
                }
            />
            <Switch
                id="et-udp-fec"
                icon={<IconShieldLine />}
                title={strings().advanced.udpFec}
                subtitle={() => strings().advanced.udpFecSubtitle}
                checked={() => state.flags.enableUdpFec}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.enableUdpFec = checked;
                    })
                }
            />
            <Show when={state.flags.enableUdpFec}>
                <Switch
                    id="et-udp-fec-kcp"
                    icon={<IconShieldLine />}
                    title={strings().advanced.udpFecKcp}
                    subtitle={() => strings().advanced.udpFecKcpSubtitle}
                    checked={() => state.flags.enableUdpFecKcp}
                    onChange={checked =>
                        setState(draft => {
                            draft.flags.enableUdpFecKcp = checked;
                        })
                    }
                />
                <Switch
                    id="et-udp-fec-quic"
                    icon={<IconShieldLine />}
                    title={strings().advanced.udpFecQuic}
                    subtitle={() => strings().advanced.udpFecQuicSubtitle}
                    checked={() => state.flags.enableUdpFecQuic}
                    onChange={checked =>
                        setState(draft => {
                            draft.flags.enableUdpFecQuic = checked;
                        })
                    }
                />
            </Show>
            <Switch
                id="et-accept-dns"
                icon={<IconMagicLine />}
                title={strings().advanced.magicDns}
                subtitle={() =>
                    magicDnsConflict() ? strings().advanced.magicDnsNeedsTun : strings().advanced.magicDnsSubtitle
                }
                checked={() => state.flags.acceptDns}
                disabled={magicDnsConflict}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.acceptDns = checked;
                    })
                }
            />
            <Show when={state.flags.acceptDns}>
                <TextField
                    id="et-dns-domain"
                    label={strings().advanced.dnsSuffix}
                    helper={strings().advanced.dnsSuffixHelper}
                    placeholder={DEFAULT_DNS_DOMAIN}
                    value={() => state.dns.domain}
                    onInput={setDnsDomain}
                    error={errors.dnsDomain}
                    showErrorAlways={showAllErrors}
                    monospace
                />
            </Show>
            <TextField
                id="et-mtu"
                label={strings().advanced.mtu}
                helper={strings().advanced.mtuHelper}
                inputMode="numeric"
                value={() => state.flags.mtu}
                onInput={val =>
                    setState(draft => {
                        draft.flags.mtu = val;
                    })
                }
                error={errors.mtu}
                showErrorAlways={showAllErrors}
                monospace
            />
        </Section>
    );
}
