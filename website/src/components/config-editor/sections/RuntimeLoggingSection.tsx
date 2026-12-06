import IconFileTextLine from '~icons/ri/file-text-line';
import IconTerminalBoxLine from '~icons/ri/terminal-box-line';
import IconTerminalLine from '~icons/ri/terminal-line';
import { LOG_LEVELS, type LogLevel } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Select } from '../../common/Select';
import { TextField } from '../../common/TextField';

export function RuntimeLoggingSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors } = controller;

    const levelOptions = () =>
        LOG_LEVELS.map(level => ({
            value: level,
            label: level === '' ? strings().advanced.logLevelDefault : level
        }));

    return (
        <Section
            sectionId="sec-runtime"
            title={strings().advanced.runtimeTitle}
            description={strings().advanced.runtimeDescription}
            icon={<IconTerminalBoxLine />}
            collapsible
        >
            <TextField
                id="et-rpc-portal"
                label={strings().advanced.rpcPortal}
                helper={strings().advanced.rpcPortalHelper}
                placeholder="127.0.0.1:15888"
                value={() => state.runtime.rpcPortal}
                onInput={val =>
                    setState(draft => {
                        draft.runtime.rpcPortal = val;
                    })
                }
                error={errors.rpcPortal}
                showErrorAlways={showAllErrors}
                monospace
            />
            <Select<LogLevel>
                id="et-console-log-level"
                label={strings().advanced.consoleLogLevel}
                icon={<IconTerminalLine />}
                value={() => state.runtime.consoleLogLevel}
                options={levelOptions()}
                onChange={val =>
                    setState(draft => {
                        draft.runtime.consoleLogLevel = val;
                    })
                }
            />
            <Select<LogLevel>
                id="et-file-log-level"
                label={strings().advanced.fileLogLevel}
                icon={<IconFileTextLine />}
                value={() => state.runtime.fileLogLevel}
                options={levelOptions()}
                onChange={val =>
                    setState(draft => {
                        draft.runtime.fileLogLevel = val;
                    })
                }
            />
            <TextField
                id="et-file-log-dir"
                label={strings().advanced.fileLogDir}
                placeholder="/var/log/easytier"
                value={() => state.runtime.fileLogDir}
                onInput={val =>
                    setState(draft => {
                        draft.runtime.fileLogDir = val;
                    })
                }
                monospace
            />
            <TextField
                id="et-file-log-file"
                label={strings().advanced.fileLogFile}
                placeholder="easytier"
                value={() => state.runtime.fileLogFile}
                onInput={val =>
                    setState(draft => {
                        draft.runtime.fileLogFile = val;
                    })
                }
                monospace
            />
        </Section>
    );
}
