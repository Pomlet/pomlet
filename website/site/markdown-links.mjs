// Wiki pages link each other by relative .md paths, which GitHub follows in the repository. On the site a page
// foo.md is served as foo/, one directory deeper than its file (index.md excepted), so those links become page URLs.
const relativeMd = /^(?![a-z][a-z0-9+.-]*:|\/|#)([^?#]*?)(index)?\.md(#.*)?$/i;

function pageUrl(node, ctx) {
	const match = relativeMd.exec(node.url);
	if (!match) return;

	const [, path, index, hash = ''] = match;
	const fromIndex = /\/index\.mdx?$/.test(ctx.fileURL?.pathname ?? '');
	ctx.setProperty(node, 'url', `${fromIndex ? '' : '../'}${index ? path : `${path}/`}${hash}` || './');
}

export default { name: 'markdown-links', link: pageUrl, definition: pageUrl };
