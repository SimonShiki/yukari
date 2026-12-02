import DefaultLayout from '@kobalte/solidbase/default-theme/Layout.jsx';
import { DefaultThemeComponentsProvider } from '@kobalte/solidbase/default-theme/context.jsx';
import type { ParentProps } from 'solid-js';
import Article from './components/Article';
import Features from './components/Features';
import Footer from './components/Footer';
import Header from './components/Header';
import Hero from './components/Hero';
import ThemeSelector from './components/ThemeSelector';
import './styles/colors.css';
import './styles/tokens.css';
import './styles/theme.css';

export default function Layout(props: ParentProps) {
    return (
        <DefaultThemeComponentsProvider components={{ Article, Header, Hero, Features, Footer, ThemeSelector }} force>
            <DefaultLayout>{props.children}</DefaultLayout>
        </DefaultThemeComponentsProvider>
    );
}
