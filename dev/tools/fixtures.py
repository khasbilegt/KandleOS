"""Fixture books for the emulator: three from Project Gutenberg, the rest generated."""
import hashlib, struct, sys, urllib.request, zipfile, zlib
from html import escape
from pathlib import Path

DOWNLOADS = {"moby": 2701, "pride": 1342, "spiritual": 14741}


def epub(path, title, author, lang, chapters, about=""):
    """A minimal EPUB 3 without a cover. chapters = [(title, [paragraphs])]; about: its description, may be HTML."""
    items = "".join(f'<item id="c{i}" href="c{i}.xhtml" media-type="application/xhtml+xml"/>' for i in range(len(chapters)))
    spine = "".join(f'<itemref idref="c{i}"/>' for i in range(len(chapters)))
    opf = ('<?xml version="1.0" encoding="utf-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">'
           '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
           f'<dc:identifier id="id">{path.stem}</dc:identifier><dc:title>{escape(title)}</dc:title>'
           + (f'<dc:creator>{escape(author)}</dc:creator>' if author else '')
           + (f'<dc:description>{escape(about)}</dc:description>' if about else '')
           + f'<dc:language>{lang}</dc:language></metadata><manifest>'
           '<item id="nav" href="nav.xhtml" properties="nav" media-type="application/xhtml+xml"/>'
           f'{items}</manifest><spine>{spine}</spine></package>')
    page = lambda t, body: ('<?xml version="1.0" encoding="utf-8"?><html xmlns="http://www.w3.org/1999/xhtml" '
                            f'xmlns:epub="http://www.idpf.org/2007/ops"><head><title>{escape(t)}</title></head><body>{body}</body></html>')
    nav = page("Contents", '<nav epub:type="toc"><ol>' + "".join(
        f'<li><a href="c{i}.xhtml">{escape(t)}</a></li>' for i, (t, _) in enumerate(chapters)) + "</ol></nav>")
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("mimetype", "application/epub+zip", zipfile.ZIP_STORED)
        z.writestr("META-INF/container.xml", '<?xml version="1.0"?><container version="1.0" '
                   'xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="content.opf" '
                   'media-type="application/oebps-package+xml"/></rootfiles></container>')
        z.writestr("content.opf", opf)
        z.writestr("nav.xhtml", nav)
        for i, (t, paragraphs) in enumerate(chapters):
            z.writestr(f"c{i}.xhtml", page(t, f"<h2>{escape(t)}</h2>" + "".join(f"<p>{escape(p)}</p>" for p in paragraphs)))


def pdf(path, pages=12):
    objects = ["<< /Type /Catalog /Pages 2 0 R >>",
               "<< /Type /Pages /Count %d /Kids [%s] >>" % (pages, " ".join(f"{4 + 2 * i} 0 R" for i in range(pages))),
               "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    for i in range(pages):
        lines = [f"Field Notes, page {i + 1}.", "The tide tables were kept by hand.", "Every reading was taken twice.",
                 "A third was taken when the two did not agree."]
        stream = "BT /F1 18 Tf 60 720 Td 26 TL " + " ".join(f"({l}) Tj T*" for l in lines) + " ET"
        objects.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 800] /Resources << /Font << /F1 3 0 R >> >> /Contents {5 + 2 * i} 0 R >>")
        objects.append(f"<< /Length {len(stream)} >>\nstream\n{stream}\nendstream")
    out, offsets = b"%PDF-1.4\n", []
    for n, body in enumerate(objects, 1):
        offsets.append(len(out))
        out += f"{n} 0 obj\n{body}\nendobj\n".encode()
    xref = len(out)
    out += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode()
    out += "".join(f"{o:010d} 00000 n \n" for o in offsets).encode()
    out += f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
    path.write_bytes(out)


MN = "Чингис хааны язгуур дээр тэнгэрээс заяат төрсөн Бөртэ чоно ажгуу. Гэргий нь Гуа марал ажээ. Тэнгис далайг гаталж ирэв. "
RU = "В начале июля, в чрезвычайно жаркое время, под вечер, один молодой человек вышел из своей каморки. "
EN = "The morning was grey and very still. Nobody on the quay had anything to say, and the boats did not move. "


def chapters(sentence, word, count=6):
    return [(f"{word} {n}", [sentence * 4 for _ in range(12)]) for n in range(1, count + 1)]


def png(width, height):
    rows = b"".join(b"\0" + bytes((0 if (x // 40 + y // 40) % 2 else 180) for x in range(width)) for y in range(height))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def locked_pdf(path, password=b"secret"):
    """One blank page behind the standard handler's 40 bit password."""
    pad = bytes.fromhex("28BF4E5E4E758A4164004E56FFFA01082E2E00B6D0683E802F0CA9FE6453697A")

    def rc4(key, data):
        s, j = list(range(256)), 0
        for i in range(256):
            j = (j + s[i] + key[i % len(key)]) % 256
            s[i], s[j] = s[j], s[i]
        i, j, out = 0, 0, bytearray()
        for byte in data:
            i = (i + 1) % 256
            j = (j + s[i]) % 256
            s[i], s[j] = s[j], s[i]
            out.append(byte ^ s[(s[i] + s[j]) % 256])
        return bytes(out)

    padded, file_id, rights = (password + pad)[:32], b"0123456789abcdef", -4
    owner = rc4(hashlib.md5(padded).digest()[:5], padded)
    user = rc4(hashlib.md5(padded + owner + struct.pack("<i", rights) + file_id).digest()[:5], pad)
    objects = [b"<< /Type /Catalog /Pages 2 0 R >>", b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
               b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] >>",
               b"<< /Filter /Standard /V 1 /R 2 /O <%s> /U <%s> /P %d >>" % (owner.hex().encode(), user.hex().encode(), rights)]
    out, offsets = bytearray(b"%PDF-1.4\n"), []
    for n, body in enumerate(objects, 1):
        offsets.append(len(out))
        out += b"%d 0 obj\n%s\nendobj\n" % (n, body)
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objects) + 1)
    out += b"".join(b"%010d 00000 n \n" % o for o in offsets)
    out += (b"trailer\n<< /Size %d /Root 1 0 R /Encrypt 4 0 R /ID [<%s> <%s>] >>\nstartxref\n%d\n%%%%EOF\n"
            % (len(objects) + 1, file_id.hex().encode(), file_id.hex().encode(), xref))
    path.write_bytes(out)


def blank_epub(path):
    """One chapter with nothing in it: a book that must not read as finished."""
    epub(path, "Blank", "", "en", [("Blank", [])])
    with zipfile.ZipFile(path) as z:
        entries = [(info, z.read(info)) for info in z.infolist()]
    with zipfile.ZipFile(path, "w") as z:
        for info, data in entries:
            z.writestr(info, data.replace(b"<h2>Blank</h2>", b""))


ABOUT = ("<p>A keeper on a <i>nameless</i> rock writes down the weather for forty years, and finds that the pages have begun "
         "to answer.</p>\n<p>Тэнгис, салхи &amp; гэрэл.</p>" + "<p>And so it goes on, longer than any place has room for.</p>" * 12)


def stock(folder: Path):
    """What brings up KOReader's own windows (dev/scenarios/pp_stock.lua): links, a footnote, a picture, comics,
    a locked and a damaged file; and a book that says what it is about (pp_tabs.lua)."""
    folder.mkdir(parents=True, exist_ok=True)
    filler = "<p>" + "The quiet reader turned another page and found the same patient words waiting there. " * 12 + "</p>"
    links = ('<h1>Links</h1><p><a href="http://example.com/a/rather/long/address?with=a&amp;query=in+it">An outside web address</a></p>'
             '<p>A footnote follows here<a epub:type="noteref" href="c2.xhtml#n1">[1]</a> and text.</p>'
             '<p><a href="c1.xhtml">Go to the chapter with a picture</a></p>'
             '<p><a href="other.html">A loose file</a></p><p><a href="mailto:someone@example.com">A letter</a></p>' + filler * 3)
    picture = '<h1>Picture</h1><p><img src="i.png" alt="x" style="width:100%"/></p>' + filler * 3
    notes = ('<h1>Notes</h1><aside epub:type="footnote" id="n1"><p>1. Тайлбар: Өвөг дээдсийн үг. '
             'A short <i>footnote</i> about the words above.</p></aside>' + filler)
    rich = folder / "rich.epub"
    epub(rich, "Links and Notes", "A Writer", "en", [("Links", []), ("Picture", []), ("Notes", [])])
    # The same book with our own bodies.
    with zipfile.ZipFile(rich) as z:
        parts = {n: z.read(n) for n in z.namelist()}
    for i, body in enumerate((links, picture, notes)):
        parts[f"c{i}.xhtml"] = ('<?xml version="1.0" encoding="utf-8"?><html xmlns="http://www.w3.org/1999/xhtml" '
                                f'xmlns:epub="http://www.idpf.org/2007/ops"><head><title>c{i}</title></head><body>{body}</body></html>').encode()
    parts["content.opf"] = parts["content.opf"].replace(b"</manifest>", b'<item id="img" href="i.png" media-type="image/png"/></manifest>')
    parts["i.png"] = png(600, 600)
    with zipfile.ZipFile(rich, "w") as z:
        for name, data in parts.items():
            z.writestr(name, data)
    (folder / "damaged.epub").write_bytes(rich.read_bytes()[:700])
    with zipfile.ZipFile(folder / "comic.cbz", "w") as z:
        for i in range(3):
            z.writestr(f"{i}.png", png(800, 1100))
    locked_pdf(folder / "locked.pdf")
    blank_epub(folder / "blank.epub")
    epub(folder / "about.epub", "The Lighthouse Keeper’s Almanac", "Ines Marchetti", "en", [("One", ["The lamp was lit."])], ABOUT)


def build(folder: Path):
    folder.mkdir(parents=True, exist_ok=True)
    for name, number in DOWNLOADS.items():
        target = folder / f"{name}.epub"
        if not target.exists():
            url = f"https://www.gutenberg.org/ebooks/{number}.epub3.images"
            print("downloading", url)
            request = urllib.request.Request(url, headers={"User-Agent": "dev-fixtures/1.0"})
            target.write_bytes(urllib.request.urlopen(request, timeout=60).read())
    epub(folder / "nocover.epub", "A Quiet Harbour", "M. Lindqvist", "en", chapters(EN, "Chapter"))
    epub(folder / "longtitle.epub", "Путешествие по Северной Монголии и пустыне Гоби с описанием нравов, обычаев и преданий местных жителей",
         "Константин Константинопольский-Заречный и Екатерина Преображенская", "ru", chapters(RU, "Глава"))
    epub(folder / "mongol.epub", "Монголын нууц товчоо", "", "mn", chapters(MN, "Бүлэг"))
    epub(folder / "crime.epub", "Преступление и наказание", "Фёдор Достоевский", "ru", chapters(RU, "Глава"))
    pdf(folder / "fieldnotes.pdf")
    stock(folder / "stock")
    print("fixtures in", folder)


if __name__ == "__main__":
    build(Path(sys.argv[1]))
