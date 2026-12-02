import linuxScreenshot from '../../assets/screenshots/linux.webp';
import mobileScreenshot from '../../assets/screenshots/mobile.webp';
import styles from './AppShowcase.module.css';

export default function AppShowcase() {
    return (
        <div class={styles.showcase} aria-label="Yukari desktop and mobile interface">
            <div class={styles.stage}>
                <figure class={styles.desktopFrame}>
                    <img
                        src={linuxScreenshot}
                        alt="Yukari desktop application showing active virtual networks and configuration"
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
                        alt="Yukari Android application showing service mode status, virtual IP, and traffic metrics"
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
