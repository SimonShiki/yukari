import { useLocale } from '@kobalte/solidbase/client';
import type { ChangelogLocale } from '../../updates/types';

export interface ChangelogStrings {
    title: string;
    subtitle: string;
    tabsLabel: string;
    tabStable: string;
    tabCanary: string;
    latestBadge: string;
    breakingBadge: string;
    fallbackNotice: string;
    recommendedTitle: string;
    recommendedAction: string;
    downloadsSummary: (count: number) => string;
    groupApp: string;
    groupCli: string;
    groupService: string;
    groupOther: string;
    mirrorOn: string;
    mirrorOff: string;
    mirrorToggleTitle: string;
    copySha256: string;
    copiedSha256: string;
    copyFailed: string;
    viewOnGithub: string;
    permalinkLabel: (version: string) => string;
    emptyStableTitle: string;
    emptyStableHint: string;
    canaryWarningTitle: string;
    canaryWarningBody: string;
    canaryLatestBadge: string;
    canaryNotesHeading: string;
    canaryHistorySummary: (count: number) => string;
    canaryEmptyTitle: string;
    canaryEmptyHint: string;
    canaryNoNotes: string;
    acceleratedTag: string;
    commitLabel: string;
}

const EN_STRINGS: ChangelogStrings = {
    title: 'Changelog',
    subtitle: 'Release notes and downloads for every published version of Yukari.',
    tabsLabel: 'Release channels',
    tabStable: 'Stable',
    tabCanary: 'Canary',
    latestBadge: 'Latest',
    breakingBadge: 'Breaking change',
    fallbackNotice: 'Translated notes are not available for this release yet. Showing English notes.',
    recommendedTitle: 'Recommended for your device',
    recommendedAction: 'Download',
    downloadsSummary: count => `Downloads (${count})`,
    groupApp: 'Application',
    groupCli: 'CLI (optional)',
    groupService: 'Android service module',
    groupOther: 'Other files',
    mirrorOn: 'CN mirror: On',
    mirrorOff: 'CN mirror: Off',
    mirrorToggleTitle: 'Switch between gh-proxy.org mirror and direct GitHub downloads',
    copySha256: 'SHA-256',
    copiedSha256: 'Copied SHA-256',
    copyFailed: 'Failed to copy checksum',
    viewOnGithub: 'GitHub Release',
    permalinkLabel: version => `Copy link to ${version}`,
    emptyStableTitle: 'No published releases yet',
    emptyStableHint: 'Check GitHub Releases for available builds.',
    canaryWarningTitle: 'Unstable development builds',
    canaryWarningBody:
        'Canary builds are generated automatically from recent commits and are not checked by the in-app updater. When signing secrets are unavailable, canary APKs may be debug-signed. Notes below come directly from commit messages in English.',
    canaryLatestBadge: 'Latest Canary',
    canaryNotesHeading: 'Changes',
    canaryHistorySummary: count => `Previous canary builds (${count})`,
    canaryEmptyTitle: 'No canary builds published',
    canaryEmptyHint: 'Canary builds appear here after a manual release workflow dispatch.',
    canaryNoNotes: 'No commit notes were attached to this canary build.',
    acceleratedTag: 'CN mirror',
    commitLabel: 'Commit'
};

const ZH_STRINGS: ChangelogStrings = {
    title: '更新日志',
    subtitle: 'Yukari 历次正式版本的更新说明与历史安装包下载。',
    tabsLabel: '发布通道',
    tabStable: '正式版',
    tabCanary: 'Canary 测试版',
    latestBadge: '最新',
    breakingBadge: '破坏性变更',
    fallbackNotice: '此版本暂未提供中文更新日志，当前显示英文原文。',
    recommendedTitle: '当前设备推荐',
    recommendedAction: '下载',
    downloadsSummary: count => `下载文件 (${count})`,
    groupApp: '应用程序',
    groupCli: 'CLI 命令行工具（可选）',
    groupService: 'Android 服务模块',
    groupOther: '其他文件',
    mirrorOn: '国内加速：开',
    mirrorOff: '国内加速：关',
    mirrorToggleTitle: '在 gh-proxy.org 加速镜像与 GitHub 直连下载之间切换',
    copySha256: 'SHA-256',
    copiedSha256: '已复制 SHA-256',
    copyFailed: '复制校验和失败',
    viewOnGithub: 'GitHub Release',
    permalinkLabel: version => `复制 ${version} 的链接`,
    emptyStableTitle: '暂无已发布的正式版本',
    emptyStableHint: '请前往 GitHub Releases 查看可用构建。',
    canaryWarningTitle: '不稳定的开发构建',
    canaryWarningBody:
        'Canary 构建由最新提交生成，应用内置更新器不会自动检查此通道。在未配置签名密钥时，Canary APK 可能使用 debug 签名。以下变更日志直接来自英文提交记录。',
    canaryLatestBadge: '最新 Canary',
    canaryNotesHeading: '变更内容',
    canaryHistorySummary: count => `更早的 Canary 构建 (${count})`,
    canaryEmptyTitle: '暂无已发布的 Canary 构建',
    canaryEmptyHint: '手动触发发布工作流后，Canary 构建会显示在这里。',
    canaryNoNotes: '此 Canary 构建未附带变更说明。',
    acceleratedTag: '国内加速',
    commitLabel: '提交'
};

export function useChangelogLocale(): () => ChangelogLocale {
    const locale = useLocale();
    return () => (locale.currentLocale().code.toLowerCase().startsWith('zh') ? 'zh' : 'en');
}

export function useChangelogStrings(): () => ChangelogStrings {
    const locale = useChangelogLocale();
    return () => (locale() === 'zh' ? ZH_STRINGS : EN_STRINGS);
}
