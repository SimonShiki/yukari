import { useLocale } from '@kobalte/solidbase/client';

export interface ThemeStrings {
    header: {
        mainNavLabel: string;
        githubLabel: string;
        openNavLabel: string;
        closeNavLabel: string;
        mobileNavLabel: string;
        openMenuLabel: string;
        closeMenuLabel: string;
        drawerLabel: string;
        menu: string;
    };
    themeSelector: {
        triggerLabel: string;
        menuLabel: string;
        light: string;
        dark: string;
        system: string;
    };
    localeSelector: {
        triggerLabel: string;
        menuLabel: string;
    };
    features: {
        sectionLabel: string;
        playAnimations: string;
        pauseAnimations: string;
    };
    footer: {
        githubLabel: string;
    };
    appShowcase: {
        showcaseLabel: string;
        desktopAlt: string;
        mobileAlt: string;
    };
    logo: {
        ariaLabel: string;
        title: string;
    };
    lastUpdated: {
        label: string;
    };
    toc: {
        heading: string;
    };
    article: {
        previous: string;
        next: string;
    };
    search: {
        triggerLabel: string;
        triggerText: string;
        dialogLabel: string;
        inputPlaceholder: string;
        clearLabel: string;
        closeLabel: string;
        emptyPrompt: string;
        noResults: string;
        navigateHint: string;
        selectHint: string;
        closeHint: string;
    };
    download: {
        buttonDefault: string;
        buttonWindows: string;
        buttonLinux: string;
        buttonAndroid: string;
        otherVersionsPrefix: string;
        otherVersionsLink: string;
        acceleratedNote: string;
        copyCommandLabel: string;
        copiedCommandLabel: string;
    };
}

const EN_STRINGS: ThemeStrings = {
    header: {
        mainNavLabel: 'Main navigation',
        githubLabel: 'GitHub repository',
        openNavLabel: 'Open navigation',
        closeNavLabel: 'Close navigation',
        mobileNavLabel: 'Mobile navigation',
        openMenuLabel: 'Open documentation menu',
        closeMenuLabel: 'Close documentation menu',
        drawerLabel: 'Documentation navigation',
        menu: 'Menu'
    },
    themeSelector: {
        triggerLabel: 'Change theme mode',
        menuLabel: 'Theme mode',
        light: 'Light',
        dark: 'Dark',
        system: 'System'
    },
    localeSelector: {
        triggerLabel: 'Change language',
        menuLabel: 'Language'
    },
    features: {
        sectionLabel: 'Features',
        playAnimations: 'Play animations',
        pauseAnimations: 'Pause animations'
    },
    footer: {
        githubLabel: 'Yukari on GitHub'
    },
    appShowcase: {
        showcaseLabel: 'Yukari desktop and mobile interface',
        desktopAlt: 'Yukari desktop application showing active virtual networks and configuration',
        mobileAlt: 'Yukari Android application showing service mode status, virtual IP, and traffic metrics'
    },
    logo: {
        ariaLabel: 'Yukari logo, click to replay animation',
        title: 'Replay logo animation'
    },
    lastUpdated: {
        label: 'Last updated:'
    },
    toc: {
        heading: 'On This Page'
    },
    article: {
        previous: 'Previous',
        next: 'Next'
    },
    search: {
        triggerLabel: 'Search documentation',
        triggerText: 'Search',
        dialogLabel: 'Search documentation',
        inputPlaceholder: 'Search pages and headings…',
        clearLabel: 'Clear search query',
        closeLabel: 'Close search',
        emptyPrompt: 'Pages',
        noResults: 'No matching results found for',
        navigateHint: 'Navigate',
        selectHint: 'Open',
        closeHint: 'Close'
    },
    download: {
        buttonDefault: 'Download',
        buttonWindows: 'Download for Windows',
        buttonLinux: 'Download for Linux',
        buttonAndroid: 'Download for Android',
        otherVersionsPrefix: 'Want another version?',
        otherVersionsLink: 'Download here',
        acceleratedNote: 'CN mirror',
        copyCommandLabel: 'Copy install command',
        copiedCommandLabel: 'Copied'
    }
};

const ZH_STRINGS: ThemeStrings = {
    header: {
        mainNavLabel: '主导航',
        githubLabel: 'GitHub 仓库',
        openNavLabel: '打开导航栏',
        closeNavLabel: '关闭导航栏',
        mobileNavLabel: '移动端导航',
        openMenuLabel: '打开文档目录',
        closeMenuLabel: '关闭文档目录',
        drawerLabel: '文档导航',
        menu: '菜单'
    },
    themeSelector: {
        triggerLabel: '切换外观主题',
        menuLabel: '主题模式',
        light: '浅色',
        dark: '深色',
        system: '跟随系统'
    },
    localeSelector: {
        triggerLabel: '切换语言',
        menuLabel: '语言'
    },
    features: {
        sectionLabel: '功能特性',
        playAnimations: '播放动画',
        pauseAnimations: '暂停动画'
    },
    footer: {
        githubLabel: '在 GitHub 查看 Yukari'
    },
    appShowcase: {
        showcaseLabel: 'Yukari 桌面端与移动端界面预览',
        desktopAlt: 'Yukari 桌面端界面，展示正在运行的虚拟网络与配置',
        mobileAlt: 'Yukari Android 端界面，展示服务模式状态、虚拟 IP 与流量统计'
    },
    logo: {
        ariaLabel: 'Yukari 图标，点击重播动画',
        title: '重播动画'
    },
    lastUpdated: {
        label: '最后更新：'
    },
    toc: {
        heading: '本页目录'
    },
    article: {
        previous: '上一页',
        next: '下一页'
    },
    search: {
        triggerLabel: '搜索文档',
        triggerText: '搜索',
        dialogLabel: '搜索文档',
        inputPlaceholder: '搜索页面与标题…',
        clearLabel: '清空搜索内容',
        closeLabel: '关闭搜索',
        emptyPrompt: '页面',
        noResults: '未找到与以下内容匹配的结果：',
        navigateHint: '选择',
        selectHint: '打开',
        closeHint: '关闭'
    },
    download: {
        buttonDefault: '下载',
        buttonWindows: '下载 Windows 版',
        buttonLinux: '下载 Linux 版',
        buttonAndroid: '下载 Android 版',
        otherVersionsPrefix: '需要其他版本？',
        otherVersionsLink: '在此下载',
        acceleratedNote: '国内加速',
        copyCommandLabel: '复制安装命令',
        copiedCommandLabel: '已复制'
    }
};

export function useThemeStrings(): () => ThemeStrings {
    const locale = useLocale();
    return () => (locale.currentLocale().code.toLowerCase().startsWith('zh') ? ZH_STRINGS : EN_STRINGS);
}
