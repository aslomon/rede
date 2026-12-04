import Link from "next/link";
import { notFound } from "next/navigation";
import { isLocale, site } from "@/lib/site";
import { getDictionary } from "@/i18n/dictionaries";
import { DocArticle } from "@/components/doc-article";

export default async function DocSetup(props: PageProps<"/[locale]">) {
  const { locale } = await props.params;
  if (!isLocale(locale)) notFound();
  const page = getDictionary(locale).docs.pages.setup;
  const release = page.release;

  return (
    <>
      <DocArticle title={page.title} blocks={page.blocks} />
      <section id="release" className="mt-12 scroll-mt-24 hairline-t pt-8">
        <h2 className="t-h2 text-cloud">{release.title}</h2>
        <p className="t-body mt-3 max-w-[65ch]">{release.intro}</p>
        <Link
          href={site.releaseNotes}
          className="mt-3 inline-block text-sm text-violet-soft underline underline-offset-4 hover:text-cloud"
        >
          {release.notesLink}
        </Link>
        <div className="mt-7 space-y-6">
          {release.blocks.map((block) => (
            <div key={block.h} className="max-w-[65ch]">
              <h3 className="t-h3 text-cloud">{block.h}</h3>
              <p className="t-body mt-2">{block.p}</p>
            </div>
          ))}
        </div>
      </section>
    </>
  );
}
