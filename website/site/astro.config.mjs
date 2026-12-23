// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import { satteri } from '@astrojs/markdown-satteri';
import markdownLinks from './markdown-links.mjs';

export default defineConfig({
	markdown: { processor: satteri({ mdastPlugins: [markdownLinks] }) },
	integrations: [
		starlight({
			title: 'Pomlet',
			favicon: '/favicon.svg',
			head: [
				{ tag: 'link', attrs: { rel: 'icon', href: '/favicon-32.png', type: 'image/png', sizes: '32x32' } },
				// A language picked in the menu stops the home page from following the browser's language.
				{
					tag: 'script',
					content:
						'document.addEventListener("change",function(e){if(e.target.closest("starlight-lang-select"))try{localStorage.setItem("lang","chosen")}catch(_){}})',
				},
			],
			defaultLocale: 'root',
			locales: {
				root: { label: 'English', lang: 'en' },
				de: { label: 'Deutsch', lang: 'de' },
			},
			social: [{ icon: 'github', label: 'GitHub', href: 'https://github.com/pomlet/pomlet' }],
			sidebar: [
				{ label: 'Wiki', translations: { de: 'Wiki' }, link: '/wiki/' },
				{ label: 'Install', translations: { de: 'Installation' }, items: [{ autogenerate: { directory: 'wiki/install' } }] },
				{ label: 'Troubleshooting', translations: { de: 'Fehlerbehebung' }, link: '/wiki/troubleshooting/' },
			],
			customCss: ['./src/styles/theme.css'],
			components: {
				SiteTitle: './src/components/SiteTitle.astro',
				ThemeProvider: './src/components/ThemeProvider.astro',
				ThemeSelect: './src/components/ThemeSelect.astro',
				SocialIcons: './src/components/SocialIcons.astro',
				LanguageSelect: './src/components/LanguageSelect.astro',
			},
		}),
	],
});
