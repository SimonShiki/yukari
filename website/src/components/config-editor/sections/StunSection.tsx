import IconServerLine from '~icons/ri/server-line';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { TextField } from '../../common/TextField';

export function StunSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors } = controller;

    return (
        <Section
            sectionId="sec-stun"
            title={strings().advanced.stunTitle}
            description={strings().advanced.stunDescription}
            icon={<IconServerLine />}
            collapsible
        >
            <TextField
                id="et-stun-servers"
                label={strings().advanced.stunServers}
                helper={strings().advanced.stunServersHelper}
                placeholder="stun.example.com:3478"
                value={() => state.stunServersText}
                onInput={val =>
                    setState(draft => {
                        draft.stunServersText = val;
                    })
                }
                error={errors.stunServers}
                showErrorAlways={showAllErrors}
                multiline
                rows={3}
                monospace
            />
            <TextField
                id="et-tcp-stun-servers"
                label={strings().advanced.tcpStunServers}
                helper={strings().advanced.tcpStunServersHelper}
                placeholder="stun.example.com:3478"
                value={() => state.tcpStunServersText}
                onInput={val =>
                    setState(draft => {
                        draft.tcpStunServersText = val;
                    })
                }
                error={errors.tcpStunServers}
                showErrorAlways={showAllErrors}
                multiline
                rows={3}
                monospace
            />
            <TextField
                id="et-stun-servers-v6"
                label={strings().advanced.ipv6StunServers}
                helper={strings().advanced.ipv6StunServersHelper}
                placeholder="stun.example.com:3478"
                value={() => state.stunServersV6Text}
                onInput={val =>
                    setState(draft => {
                        draft.stunServersV6Text = val;
                    })
                }
                error={errors.stunServersV6}
                showErrorAlways={showAllErrors}
                multiline
                rows={3}
                monospace
            />
        </Section>
    );
}
