import { getFontPreloadLinkAttrs } from "@kobalte/solidbase/default-theme/fonts.js";
import { getHtmlProps } from "@kobalte/solidbase/server";
import { HydrationScript } from "@solidjs/web";
import type { ParentProps } from "solid-js";

export default function Document(props: ParentProps) {
	return (
		<html {...getHtmlProps()}>
			<head>
				<meta charset="utf-8" />
				<meta name="viewport" content="width=device-width, initial-scale=1" />
				{getFontPreloadLinkAttrs().map((attrs) => (
					<link {...attrs} />
				))}
				<HydrationScript />
			</head>
			<body>
				<div id="app">{props.children}</div>
			</body>
		</html>
	);
}
