import en from './strings/en.json';
import de from './strings/de.json';

const all: Record<string, typeof en> = { en, de };

// The home page's text in a Starlight locale (undefined for the root, English); German falls back key by key.
export function strings(locale: string | undefined): typeof en {
	return { ...en, ...all[locale ?? 'en'] };
}
