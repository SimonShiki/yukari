import { useCurrentPageData, useLocale } from '@kobalte/solidbase/client';
import styles from '@kobalte/solidbase/default-theme/components/LastUpdated.module.css';
import { useRouteConfig } from '@kobalte/solidbase/default-theme/utils.js';
import { createMemo, Show } from 'solid-js';
import { useThemeStrings } from '../utils/i18n';

export default function LastUpdated() {
    const pageData = useCurrentPageData();
    const config = useRouteConfig();
    const locale = useLocale();
    const strings = useThemeStrings();

    const formatter = createMemo(
        () => new Intl.DateTimeFormat(locale.currentLocale().code, config()?.lastUpdated || undefined)
    );
    const date = createMemo(() => {
        const lastUpdated = pageData()?.lastUpdated;
        return new Date(lastUpdated === undefined || Number.isNaN(lastUpdated) ? 0 : lastUpdated);
    });

    return (
        <p class={styles['last-updated']}>
            {strings().lastUpdated.label}{' '}
            <Show when={!Number.isNaN(pageData()?.lastUpdated)} fallback="?">
                {formatter().format(date())}
            </Show>
        </p>
    );
}
