import { createSignal } from 'solid-js';
import IconRefreshLine from '~icons/ri/refresh-line';
import IconUpload2Line from '~icons/ri/upload-2-line';
import { useEditorStrings } from '../../config-editor/i18n/index';
import { ConfigEditorContext } from '../../config-editor/store/context';
import { createConfigEditorController, type EditorTabId } from '../../config-editor/store/editorStore';
import { Button } from '../common/Button';
import { Dialog } from '../common/Dialog';
import { Snackbar } from '../common/Snackbar';
import { Tabs, type TabItem } from '../common/Tabs';
import styles from './ConfigEditorPage.module.css';
import { ConfigSearchBar } from './ConfigSearchBar';
import { ImportTomlDialog } from './ImportTomlDialog';
import { PresetsBar } from './PresetsBar';
import { TomlPreviewPane } from './TomlPreviewPane';
import { AccessSection } from './sections/AccessSection';
import { CredentialsSection } from './sections/CredentialsSection';
import { DnsZonesSection } from './sections/DnsZonesSection';
import { FlagsSection } from './sections/FlagsSection';
import { IdentitySection } from './sections/IdentitySection';
import { IpSection } from './sections/IpSection';
import { ListenersSection } from './sections/ListenersSection';
import { P2pSection } from './sections/P2pSection';
import { PeersSection } from './sections/PeersSection';
import { PublicIpv6Section } from './sections/PublicIpv6Section';
import { RelaySection } from './sections/RelaySection';
import { RoutingSection } from './sections/RoutingSection';
import { RuntimeLoggingSection } from './sections/RuntimeLoggingSection';
import { SecuritySection } from './sections/SecuritySection';
import { ServicesSection } from './sections/ServicesSection';
import { StunSection } from './sections/StunSection';
import { TuningSection } from './sections/TuningSection';
import { VpnPortalSection } from './sections/VpnPortalSection';

export function ConfigEditorPage() {
    const strings = useEditorStrings();
    const controller = createConfigEditorController(strings);

    const [importOpen, setImportOpen] = createSignal(false);
    const [resetOpen, setResetOpen] = createSignal(false);

    const tabs = (): readonly TabItem<EditorTabId>[] => [
        {
            id: 'basic',
            label: strings().page.tabBasic,
            badgeCount: controller.basicErrorCount
        },
        {
            id: 'advanced',
            label: strings().page.tabAdvanced,
            badgeCount: controller.advancedErrorCount
        },
        {
            id: 'toml',
            label: strings().page.tabToml,
            hiddenOnDesktop: true
        }
    ];

    return (
        <ConfigEditorContext value={{ controller, strings }}>
            <div class={styles.editorRoot}>
                <header class={styles.header}>
                    <div class={styles.titleGroup}>
                        <h1 class={styles.title}>{strings().page.title}</h1>
                        <p class={styles.subtitle}>{strings().page.subtitle}</p>
                    </div>
                    <div class={styles.toolbar}>
                        <Button variant="tonal" icon={<IconUpload2Line />} onClick={() => setImportOpen(true)}>
                            {strings().page.importToml}
                        </Button>
                        <Button variant="text" danger icon={<IconRefreshLine />} onClick={() => setResetOpen(true)}>
                            {strings().page.reset}
                        </Button>
                    </div>
                </header>

                <PresetsBar />

                <div class={styles.workspace}>
                    <div class={styles.formColumn}>
                        <ConfigSearchBar />
                        <Tabs
                            label={strings().page.title}
                            tabs={tabs()}
                            activeTab={controller.activeTab}
                            onSelect={controller.setActiveTab}
                            mobileOnlyClass={styles.mobileOnlyTab}
                        />

                        <form novalidate autocomplete="off" data-editor-form="" onSubmit={e => e.preventDefault()}>
                            <div
                                role="tabpanel"
                                aria-labelledby="tab-basic"
                                hidden={controller.activeTab() !== 'basic'}
                            >
                                <div class={styles.sectionStack}>
                                    <IdentitySection />
                                    <IpSection />
                                    <PeersSection />
                                </div>
                            </div>

                            <div
                                role="tabpanel"
                                aria-labelledby="tab-advanced"
                                hidden={controller.activeTab() !== 'advanced'}
                            >
                                <div class={styles.sectionStack}>
                                    <ServicesSection />
                                    <ListenersSection
                                        list="listeners"
                                        sectionId="sec-listeners"
                                        title={() => strings().advanced.listenersTitle}
                                        description={() => strings().advanced.listenersDescription}
                                    />
                                    <RoutingSection />
                                    <FlagsSection />
                                    <DnsZonesSection />
                                    <SecuritySection />
                                    <P2pSection />
                                    <RelaySection />
                                    <AccessSection />
                                    <ListenersSection
                                        list="mappedListeners"
                                        sectionId="sec-mapped-listeners"
                                        title={() => strings().advanced.mappedListenersTitle}
                                        description={() => strings().advanced.mappedListenersDescription}
                                        collapsible
                                    />
                                    <StunSection />
                                    <PublicIpv6Section />
                                    <VpnPortalSection />
                                    <CredentialsSection />
                                    <TuningSection />
                                    <RuntimeLoggingSection />
                                </div>
                            </div>

                            <div
                                role="tabpanel"
                                aria-labelledby="tab-toml"
                                class={styles.mobilePreviewPanel}
                                hidden={controller.activeTab() !== 'toml'}
                            >
                                <TomlPreviewPane />
                            </div>
                        </form>
                    </div>

                    <div class={styles.previewColumn}>
                        <TomlPreviewPane />
                    </div>
                </div>

                <ImportTomlDialog open={importOpen} onClose={() => setImportOpen(false)} />

                <Dialog
                    id="reset-confirm-dialog"
                    open={resetOpen}
                    onClose={() => setResetOpen(false)}
                    closeLabel={strings().page.close}
                    title={strings().page.resetTitle}
                    description={strings().page.resetDescription}
                    actions={
                        <>
                            <Button variant="text" onClick={() => setResetOpen(false)}>
                                {strings().page.cancel}
                            </Button>
                            <Button
                                variant="filled"
                                danger
                                onClick={() => {
                                    controller.resetConfig();
                                    setResetOpen(false);
                                }}
                            >
                                {strings().page.resetConfirm}
                            </Button>
                        </>
                    }
                />

                <Snackbar message={controller.snackbarMessage} />
            </div>
        </ConfigEditorContext>
    );
}
