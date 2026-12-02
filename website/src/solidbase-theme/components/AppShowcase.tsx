import linuxScreenshot from '../../assets/screenshots/linux.webp';
import mobileScreenshot from '../../assets/screenshots/mobile.webp';
import { useThemeStrings } from '../utils/i18n';
import styles from './AppShowcase.module.css';

export default function AppShowcase() {
    const strings = useThemeStrings();

    return (
        <div class={styles.showcase} aria-label={strings().appShowcase.showcaseLabel}>
            <div class={styles.stage}>
                <figure class={styles.desktopFrame}>
                    <img
                        src={linuxScreenshot}
                        alt={strings().appShowcase.desktopAlt}
                        width={3200}
                        height={2000}
                        fetchpriority="high"
                        decoding="async"
                        class={styles.desktopImage}
                    />
                </figure>

                <figure class={styles.mobileFrame}>
                    <img
                        src={mobileScreenshot}
                        alt={strings().appShowcase.mobileAlt}
                        width={1080}
                        height={2260}
                        decoding="async"
                        class={styles.mobileImage}
                    />
                </figure>
            </div>
        </div>
    );
}
