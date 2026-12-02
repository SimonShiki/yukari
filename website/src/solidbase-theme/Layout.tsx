import DefaultLayout from '@kobalte/solidbase/default-theme/Layout.jsx';
import type { ParentProps } from 'solid-js';

export default function Layout(props: ParentProps) {
    return <DefaultLayout>{props.children}</DefaultLayout>;
}
