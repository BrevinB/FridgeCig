#!/usr/bin/env python3
"""Download every photo you shared from FridgeCig's public CloudKit database.

Read-only: it only queries and downloads. Add --cards to also make a 1080x1920 share card
from each photo (needs Pillow: pip install pillow).

  python3 export_my_photos.py --key-id KEY_ID --key eckey.pem --friend-code ABC123 --cards
"""
import argparse, base64, hashlib, io, json, math, os, re, subprocess, sys, urllib.error, urllib.request
from datetime import datetime, timezone

try:
    from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps
except ImportError:
    Image = None

HOST = os.environ.get("CK_HOST", "https://api.apple-cloudkit.com")
CONTAINER = "iCloud.co.brevinb.fridgecig"

# The app's icons, as small PNGs, so this stays one file.
ICONS = {
    "can":
        "iVBORw0KGgoAAAANSUhEUgAAAFQAAABUCAAAAAA5AE8dAAAC/0lEQVR42u2YW0gUURjH/+7qXtTadW3JyrREqwc1pOxCBRX0XPSS"
        "Vkbgi9JFejCoiB6KostDJKK9FEX11gV672ogG2GtQUWlueVK6e62w+7OzM7O+fdSYZhrMxEkzP/pzPef8+N83xnOcD7AkiVL/7ly"
        "pn7DU7qocqbT6UBaVaV3bz5J/Euoq27d2mVF7nGRVOxZz+Pnivk05rQ9VUlm0rqekuJxKaXraZ2kEthfYpa5c4CkiKuRkaTQNU3T"
        "dJEMR1RJkBzYYQqZe06QzAhN8BcJTWRIirN2E9BDPzFyTP0xVGPKz/BB48zaJEkmBIdONwQEyUePSYrAtjMhigRJJmoMQztJBlta"
        "yVasJ4OvmUjyVZBchz1kS+tLkh1GmQWD1E76UDHGse7mu13ejSEytL6o627zxQhHF6L4lMb3hQahJXFeA4CmGMlYT9fx218+3zrR"
        "3RMjGd0BADf41W8QWi7xCgBg1eVwhiSp6yTJTPjSSgDAVUplk304k8QJNA6fiwK9vf7quqUVfp8bcmRs4MXz/lEAKG5vBI3WtEwi"
        "GWyb//3RUeCtqPAWOH64B16SjJcZh0ZJfrm5Z7nPMd5w+Or33holGTWePoALw/tq/Fu3qrF34WgkJcs5Lnd+sW9uZZETQLCj9BhM"
        "pN+Owi2d/TInSO7v3JyPdlMrtSFx507+4rraJbOKPLl2G4SeicfGXgf73qQA2LIcG1OsONXXB3tent3tckFRZF3T9D84i/6gFLqu"
        "4KuR2tn+xT/KglpQC2pBLagFtaAW1IJa0OkATaqYkX2mB0rCKHQE1dmh1QinjKbQweTGbP6mFM8brkudzIH6ye36ISaXGq/2UTLc"
        "kPd7L297mDxsYgvtZwX5oNEz0fFuf0jqWRoz2ZpdTcfLgcHewIeREUlQwJZj88wpWbBi9QJg6Mh1mIJi3q7dVTkA0mpaVRW4nE6H"
        "0wGAby9dG4ZJKOBds2FDlXv8tTAjv713/0k866ypG4iu2WXlpYXfG4iJj6HQZwWWLFma7voGDKC9tybZLPIAAAAASUVORK5CYII=",
    "mini-can":
        "iVBORw0KGgoAAAANSUhEUgAAAFQAAABUCAAAAAA5AE8dAAAC7UlEQVR42u2YT0gUURzHvzM7s7sz6qpb6pZComB/LIhwQQyKLolo"
        "UKegjgaF1w5R0KlLRn/oEBYEpReTooMeOnSIoj+QdMhUWtLIVHBTdl11d9Z9M+/XYaP8h7POS4iY72n4vXmf+f158+bND3Dl6t+X"
        "lNNdqubTNRipdJr9Hai8+3C4qjLgkcGtuW9f378aJuFQGvuStEzJ3qOCSO0ao1Vi7X6hjN8kIstcSjQtIrouCUCbsn6av91l2Qdk"
        "Gtcvw7qOnlYAzrEwjqQFWEmMJ8E5oJ5y7mr+KFm9zbeJOEUMIiNCnOhWcx+nL3mOocEYPQYC7bE/KY1dLQCeUqx4vXnKuoMS9jW8"
        "nbvwoKlhT56OVHLo3bPPwMFaSIpjT0vjRAudLUEAstfv98oAgi1dSaJ4ieM3qjRSBIAmPw6NTRgSSKuo3LN/uwRgtmZawNOee/Fs"
        "MjnnPHsVv/vIxlPZhjtwNtzWPZBIcwDg6cRAd1v43CebSYrt+MhIhxbYVqIQJPPH1JyR0ySbTU8xAcOILpujCkJb66NTUzHGTJaR"
        "VFVR1WAoVFYrCA2FHBTYDjo4Vl6Wr0qSLMlExInYQnRyx14x6JMrPm9xoaqoqkrMZCZLxDOLlwWh4IaR2Gj4dutUcvJhk7EJcqEu"
        "1IW6UBfqQl2oC91UKMvZuIEDWvhYdGqWcYtzALLskdWiUCgs0kQojRQBmcW5mZRhpFLQNV3XtwR8XrtfHjtPLcnrLShfcbokj1j4"
        "D3sqysqKNU3TdTJShmHEo9GJk61i0LHn2Sx5ZA8sbmXbJ/WChfoVKJlrGN03yhmUcjbmCs2Y8K5l94Ex59Bp7FrLvhPTGce5kbpo"
        "/sBqc908dQp0uxoZ9desNNZ8ICbS7pM7iL5frFqSWG/1pXGiO5LzXQoI3DgDzA4PTswwAGpJRW1tIej++XmxNXfijbm8J2m+Pm5b"
        "C1uq/9CRuuqt2T3CnBntf/EyIw4FoGjBAAAgETdMuHL1f+gn5c+CGP3hmWgAAAAASUVORK5CYII=",
    "bottle":
        "iVBORw0KGgoAAAANSUhEUgAAAFQAAABUCAAAAAA5AE8dAAADY0lEQVR42u2YTUhUURTHz/vyjTXjpE1GOAN+llaKQauSNAgihBCL"
        "oDYKGRVtqkULqTbSogIRclO0Ni0zDCoKsaQMFGuhllYoDY2TOdo4GM3Xe++0sMbJ5r6Zzrzoy7N69/7v+71z7zn36wEs2V9hXAJt"
        "8nZmRp4/3B835LtlTowyZ5kRnor3doQ/RUpm6UGlkryj1km8nB6xK/jeGt+P+H0RYMYbKc2AGL9zfHxXMboRDwhGQH/e+ERiqS4U"
        "1ESSMP6YogI5pco8CsUcCGsG9EW8jerniKnYKRoxQhuHo5N/aIMx03R/CzaOcACARSe5A9eMCeYeVLbMP21VsNqY6AMHIM8/yYl1"
        "7XflaXSaLiokAXUAz0WaO4zpTI4TnfaveCe+zTaCKbShVvOtUKNhq2AAtFbD9ghHbEetNnlmiRvd+QvFAje6i5Nlbh9FPBRdcRhx"
        "tCI5ZrUPsSslukbuRpytSoZZ4UW1OfP7utXNGn4spzNtg6gc/7H6hIKDNjL0HGJjrPomxAYqM3cK+y0xd+0BnMwmOxreHVupClNd"
        "TXuFDxlbh/QIRy0kaKWKR1jaUVR3kVapct57h6Xd9fHbKI5Kj7GbuXYIPdgjETxNK4TnzBVZfQZFFgLUboYxdj/GwJJFgDpknGBD"
        "XSA7CFALp/nYUJ/KmQnQVFBmdaAKLCMc0ATg632sXR6tAkikU5+0j3qm09vvPTJTC9kEGjS89yVTW99FhMKcly3RTigc6N0ZkAZN"
        "A0lnLy6WwEqABkA4s4IlZpwVwE+CQiHzHlq2DiBIG1MoYolFuid7XajaxxL7VGqgoOUpS+xtBWKgQk3MS3i4MaQTKFEHqtmDrG9q"
        "dk0nUKLOmMpt7BTnZJ1A6U1TzvQLVqlQwyRTW3M6hQbVbo4wtcJ66pWHvZyC6Y+88f2XUBU4nS8KnM7Vl/3eNEgZbOhKCacI0Ikw"
        "v4kNLeXDE4SBsbzA/lSWuHwAh8yU4T6G2MSYcOIlZB/ddU3uRLy+OZay+QZih0zLDEcvor/jYJ6Ji1658utu+RGfZFH/S6WfqrMB"
        "zL1555r2B4Igp5psdsdaM4Dn6kUvPY0LLrgUXGSK63xB3H9O+raquKQgNzeT53nQNNUzPv56cNgDSUIBAASTySTLEAwGAgEVlmzJ"
        "/g37Av1jRoMcOhs4AAAAAElFTkSuQmCC",
    "two-liter":
        "iVBORw0KGgoAAAANSUhEUgAAAFQAAABUCAAAAAA5AE8dAAAD/0lEQVR42u2YXWwUVRTHz0zna3e21DZB6BalNUhroA0l4IsrMVoI"
        "EjSRmAIGgw9EvmPgseqjRF4khg+N8cUQH4ziVzQRWSVGWk1opGmTxvBgabtdurh0u2W7M7OdmT8P3VUWtzv37k6iiT1P9+Pc39xz"
        "5szccy7R/1oEFiW9vR7z2qnBrE8PXt9vuXmxrnb6w1R7gQIUuKL4Yv6qwcCHn83r4cV9xto/PFdI3tBagXov5tuN+4Q67xWitwqI"
        "5EJbJoIvUIEoV2jnmBzGYP5tS+tuybcfJyvpy9sPT+AeGW/0gyl97ABGKnnrVjJlAM55yYeQqr2+nGjwi5FJYdkjL7QTxdvu+LDT"
        "DwAgl81ksjkAeF/yw37tDODMO9QBTmu+vH3z0mGnZyxERJmVb9VcMn2BkkjUd4WIiJ5kCmym4H+WBHe+6Qi0VfAlTvfa+C6Y/7F+"
        "D3uvH8zOJGKrC53WGJLrqmfW9cHa8Xd3h4W+uqqhZ4GT9/ZPAmeqZb5iI6oXnVdRzL1cHXP7DOJtxUNtcaS3V8PcnYK98/7BXQ5S"
        "OytnHjQxtf+fwwdSMF6tlPmSiVhXqYnNMRi7K2NuS2PyidJTkUmkt1XCfDSGqS0LTW6dRmxVBSnEN7C6y7gmh69VbugR4N1y86eB"
        "w9yn3RgG68spNAxhNMwJfRtOd3mNXS5O8DGbErgol1dRopgMc3rU8fwUn3f4vKr+ioGgZyo8hF8UDugGCz3eWm/CWs9xRkUU+7I3"
        "9AdbibBvVPwUwwzHrPw7PhGZj2itgxLPeJ+aSLR2aMyFxYr0X0l+ecF0mNmnLQHWxweamc1fKrs9Awzmd55QHmSG6uT8eJVhn2lH"
        "CjKbr5NtsRhv2aQzQ1VymaCGQ1qFCVrZYkjwHVpFKrkIXYT+Z6Fg/KK4ijNRZPj1iXxQ9WyOYaeKygWVnq6q8C49bP9sMpSLyiaJ"
        "B2odus7g09X9XFByXQYz3X89Tm0SZJbFskg2MzRBGtNFUVilBDN03BbXsEDXinNjzD5ZMozfGJKU4DUM17J7+g3gWLFBshoIqHKx"
        "XceB10tfkJQcbf7pYfP4e4V0qaN55UMhTSPTzIyPjgzdMPKV6zva2KZRjqDYMgP3ozVETXvODcyiSGavndvTRNR+3sX0ZuLYKVH3"
        "qTClvlWfWkpEc8bUjWnToID2QEt9QCaiPy/nnqujidcucAZw2+c2AMCNfXlk4/KQREQkhRo3Hv1qwgUA2BdaF7x0Wvg6qutYl0xE"
        "uaxtpWYymTtUGwotaVAkXSaiueipKPihRFKkcUPksWDNfcNOdri3P95rl7ke86qoVjSHm5Y16HpIp9lMNjN182Z8ZMIjJ2S9ZKup"
        "Ecl1HFqURfGQu06jzi6TIKRTAAAAAElFTkSuQmCC",
    "glass-ice":
        "iVBORw0KGgoAAAANSUhEUgAAAFQAAABUCAAAAAA5AE8dAAAGBElEQVR42u2Yb2wTZRzHv3e93l3X9trS0cFGgA22BbaZ4QADiDGa"
        "gRoi0UQEVCBxCCSirwwjcf5HY+I/XmhCCJFkRANhwURdIn+MvNgSAkPJBsjGYKSOtYyt6/Xftb328cVdoRt9ul15Y8x+b/rc3XPf"
        "fn/Pn8/z3ANMx3T894OZQh2e48yCKCCuxJOqmnhYUcFdU1Ve4XG4rCzLIp1Oh8eCd27c7L08Ei9Q1LJq3WPVDjbHk3Tw2rmfO2PG"
        "Rd3bXqs1ASQ8NugPBGRFUSCKojTDWVLmtDFAqrv18KjBtl53hRDiP7537TxJGPfHjCDNX7u3zUcIufysMc26EUJOby2lVyjdeoaQ"
        "4Rojmuz3JLTJlL8O90qIHGJzv5777gIke1L5RdVuFQtYI1aPEOL7rCaPV1Pt5z5CWilJ5L4dBEqad3ecvtATfHCw847apY0rrVo1"
        "A6IhxP5qsK5ZkxrpvXZ9MBAIEa3r7a4ZpQurq9wmINFVbwkZEpWReHXWc42L7B7P4wBUFQQAA06vH7p6st1/0bAoL3Z2fjy7vnbh"
        "wnK7mRO120SNqvLN/v7uS0Nx1PCG0+ecQHxg4CfwFsnplARBRDjKhMcCsqLPTycHo045SS8mEkGvPuB31JgZhmGDp1qTAOycQady"
        "yiQ9MIlOZibQxqpmAHYmZdCp+qDohhq1M8IA6crKHfuHAAdU2dg4VQUJAIpXeQgARr1yDvPhf2GMAci2Q9a5Q4BkVFRWYQOwpDWT"
        "cfzg20AqkQaABAgLwGZUVIlDAsyf1hBFg4Hw5m/xDCl0FEqIxwyJqrLHAUjLcfhLhgHSxW3uFWRCHQfklEFRSIDJhJuXtaUl7OYB"
        "ojlLaGYlyKox0SAkNg0CHVRmBmoczl1RAGQ1IAOsYdFUCHZuPJ/YDjj26+W/bwCcRE2fQlkiw84BQFr/EwLhVMtwLBaLxWKRP3dG"
        "NVFiyClkOExIEdhdWk/zSOOTg8UsACiDUQAmiTZLqaIh2DhEvK7dr2ujyIl+wO/PftNG4wktfcjgbVA+GBRcLpfL5XLil2MTatjN"
        "VFF6+pzDixM9a4u1Nu1pn7jRcXAFpM9JAPr6qEufxBXi9D6mrDwAJCLj0zfuNAuotj0veQDA9+MX2XOdjlNqLFNIk178iGRiT3aN"
        "JqIsNeg0A1SgaAN6zzIAnqrY8E1Wb9FxSk9fAyoA3o0TzQCw/62ZQpYoHafUcaoBVZuyION+MRlOqaKqDMeEnTEzVZzmE5XuSWqE"
        "U8fL0slHbVMdqADUKJY3AUADIlkqbAGi94Ea+2NLY6N28/esRsyDU6ookTOiqT3keREAYm3vk/GixKCoBlQAgG9bqRsA7g6N2/XS"
        "cUoXDcF279nt2zlepOM0n1PeGgAAE2sycWKxp8xlM4VGfUO3owoA2MwFiZqcySWL5pQUF1lsjiKe1xojHQ97ey919wxLXEHpm7+r"
        "9GQNYzWhpjmet1hmPrqRhAf+KcgpMa8GErLPL0cjcjAw4vMHkw536Zz5FbVlFntdHYhxp3KKG+jsuNgXS2QN8eHrABhrxZJFtYvL"
        "DeMUWKaQXfm+CXfScUp3GlQFAQCeXNb3azLH17lIJ1+e9FVIANPyrhk/NOVgXB5GUymlA7W22RzB5nW5FlM6TumiGlCrLKkDY1ic"
        "Weve2Fs/BZzSQ+wiR4HFMokRsl4/UTlOiK9Bf36UdInGnQYhsbjyzqiofNUOiE5gxYtAyfbJcUrvKB2oB87W958HVn899+RuhgHA"
        "T47TPNFKLhVlys6rhJB9Qhsh3pX6wt1N+9jP5zQLqEBFJYAn1M3rS9r7J8dpHtFsoHpvVQBdqdSxKeGU3lHaDjUz57ecGfh23xR3"
        "p/nT5+z3LjqemXBgkGfPl8+pF0Jd1gib4OsREd4Czivn3SV9T9MeNl4nd+YVcgq6M0mSbS+XWye0EGct33giSZLbCzvq3PRhJRAe"
        "HPTdGRnVPtT4GcUzZ5WV2YDe944WeGJb0nI+SnJE5HxLyUOc9IrlDdXVc2c7zfp1cmzoVu+1CwPKQx8fC4Lk0osBOR6fPnOfjv9H"
        "/AtT74NyuYqQzQAAAABJRU5ErkJggg==",
    "fountain-cup":
        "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",
    "app":
        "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",
}


def call(args, op, body):
    path = f"/database/1/{CONTAINER}/{args.env}/public/{op}"
    data = json.dumps(body).encode()
    date = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    digest = base64.b64encode(hashlib.sha256(data).digest()).decode()
    sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", args.key],
                         input=f"{date}:{digest}:{path}".encode(),
                         stdout=subprocess.PIPE, check=True).stdout
    req = urllib.request.Request(HOST + path, data=data, headers={
        "Content-Type": "text/plain",
        "X-Apple-CloudKit-Request-KeyID": args.key_id,
        "X-Apple-CloudKit-Request-ISO8601Date": date,
        "X-Apple-CloudKit-Request-SignatureV1": base64.b64encode(sig).decode(),
    })
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit(f"CloudKit said {e.code} for {op}: {e.read().decode(errors='replace')}")


def query(args, record_type, field, value):
    body = {"resultsLimit": 200, "query": {"recordType": record_type, "filterBy": [
        {"fieldName": field, "comparator": "EQUALS",
         "fieldValue": {"value": value, "type": "STRING"}}]}}
    while True:
        res = call(args, "records/query", body)
        yield from res.get("records", [])
        if not res.get("continuationMarker"):
            return
        body["continuationMarker"] = res["continuationMarker"]


def value(record, name):
    return record.get("fields", {}).get(name, {}).get("value")


# ---- Share cards: the app's photo layout (EntryShareLayout), drawn with Pillow ----

W, H = 1080, 1920
WHITE = (255, 255, 255)
BRANDS = {"Diet Coke": "DC", "Diet Coke Caffeine Free": "DCCF", "Coke Zero": "CZ",
          "Coke Zero Caffeine Free": "CZCF", "Regular Coke": "RC"}
EDITION_NAMES = {"Retro Lime": "Diet Coke Lime"}  # shown under a newer name than it is saved with
RATINGS = {1: ("Flat", (142, 142, 147)), 2: ("Meh", (255, 149, 0)), 3: ("Decent", (0, 122, 255)),
           4: ("Crisp", (52, 199, 89)), 5: ("Transcendent", (255, 204, 0))}
OUNCES = {"Mini Can": 7.5, "Regular Can": 12, "Glass Bottle": 12, "Glass with Ice": 12, "Tall Can": 16,
          "20oz Bottle": 20, "2 Liter": 67.6, "Freestyle Machine": 20, "7-Eleven Big Gulp": 30,
          "7-Eleven Super Big Gulp": 44, "7-Eleven Double Gulp": 50, "Sonic Small": 14,
          "Sonic Medium": 20, "Sonic Large": 32, "Sonic Route 44": 44}
SIZES = {"Small": 16, "Medium": 21, "Large": 30}
DRINK_ICONS = {"Regular Can": "can", "Tall Can": "can", "Mini Can": "mini-can", "20oz Bottle": "bottle",
               "Glass Bottle": "bottle", "2 Liter": "two-liter", "Glass with Ice": "glass-ice"}
FONT_DIRS = [os.environ.get("CARD_FONTS", ""), "/System/Library/Fonts", "/System/Library/Fonts/Supplemental"]
FONTS = {"round": ["SFNSRounded.ttf", "Arial Rounded Bold.ttf"], "plain": ["SFNS.ttf", "Arial Bold.ttf"],
         "italic": ["SFNSItalic.ttf", "Arial Italic.ttf"]}
EMOJI_FONTS = [("Apple Color Emoji.ttc", 160), ("NotoColorEmoji.ttf", 109)]
EMOJI = re.compile(
    "(?:[\U0001F1E6-\U0001F1FF]{2}|[\U0001F000-\U0001FAFF\u2600-\u27BF\u2B00-\u2BFF\u2300-\u23FF]"
    "[\uFE0F\U0001F3FB-\U0001F3FF]*(?:\u200D[\U0001F000-\U0001FAFF\u2600-\u27BF][\uFE0F\U0001F3FB-\U0001F3FF]*)*)")
_fonts = {}


def find_font(name):
    return next((os.path.join(d, name) for d in FONT_DIRS if d and os.path.exists(os.path.join(d, name))), None)


def font(kind, size, weight):
    key = (kind, size, weight)
    if key not in _fonts:
        path = next(filter(None, map(find_font, FONTS[kind])), None)
        if not path:
            sys.exit("Couldn't find the Mac system fonts. Run this on your Mac.")
        f = ImageFont.truetype(path, size)
        try:
            axes = f.get_variation_axes()
            def is_weight(a):
                n = a.get("name") or b""
                return (n.decode(errors="ignore") if isinstance(n, bytes) else n).lower() == "weight"
            f.set_variation_by_axes([min(max(weight, a["minimum"]), a["maximum"]) if is_weight(a)
                                     else a["default"] for a in axes])
        except (OSError, NotImplementedError):
            pass  # not a variable font
        _fonts[key] = f
    return _fonts[key]


def emoji_image(char, size):
    for name, strike in EMOJI_FONTS:
        path = find_font(name)
        if path:
            try:
                f = ImageFont.truetype(path, strike)
            except OSError:
                continue
            im = Image.new("RGBA", (strike * 2, strike * 2))
            ImageDraw.Draw(im).text((0, 0), char, font=f, embedded_color=True)
            box = im.getbbox()
            if box:
                im = im.crop(box)
                scale = size / max(im.size)
                return im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))), Image.LANCZOS)
    return None


def pieces(text):
    """Split into (is_emoji, text) runs: the text fonts have no emoji."""
    at = 0
    for m in EMOJI.finditer(text):
        if m.start() > at:
            yield False, text[at:m.start()]
        yield True, m.group()
        at = m.end()
    if at < len(text):
        yield False, text[at:]


def width(text, f):
    return sum(f.size * 1.15 if e else f.getlength(t) for e, t in pieces(text))


def draw_text(im, x, middle, text, f, color=WHITE, alpha=1.0):
    """Left-aligned at x, vertically centred on `middle`."""
    layer = Image.new("RGBA", im.size)
    d = ImageDraw.Draw(layer)
    for is_emoji, t in pieces(text):
        if is_emoji:
            e = emoji_image(t, f.size)
            if e:
                layer.paste(e, (round(x), round(middle - e.height / 2)))
            x += f.size * 1.15
        else:
            d.text((x, middle + f.size * 0.36), t, font=f, fill=color + (255,), anchor="ls")
            x += f.getlength(t)
    if alpha < 1:
        layer.putalpha(layer.getchannel("A").point(lambda v: round(v * alpha)))
    im.alpha_composite(layer)


def rounded(size, radius, line=0):
    """Smooth-edged rounded rectangle mask (outline only when `line` is set)."""
    k = 4
    m = Image.new("L", (round(size[0]) * k, round(size[1]) * k))
    box = (0, 0, m.width - 1, m.height - 1)
    if line:
        ImageDraw.Draw(m).rounded_rectangle(box, radius * k, outline=255, width=round(line * k))
    else:
        ImageDraw.Draw(m).rounded_rectangle(box, radius * k, fill=255)
    return m.resize((round(size[0]), round(size[1])), Image.LANCZOS)


def tint(im, x, y, mask, color, alpha):
    """Lay a colour over `im` through a mask."""
    shape = Image.new("RGBA", mask.size, color + (0,))
    shape.putalpha(mask.point(lambda v: round(v * alpha)))
    im.alpha_composite(shape, (round(x), round(y)))


def star(size, points):
    k, c = 4, size * 2
    m = Image.new("L", (size * k, size * k))
    inner = 0.45 if points == 5 else 0.3
    ImageDraw.Draw(m).polygon([
        (c + c * r * math.sin(i * math.pi / points), c - c * r * math.cos(i * math.pi / points))
        for i in range(points * 2) for r in [1 if i % 2 == 0 else inner]], fill=255)
    return m.resize((size, size), Image.LANCZOS)


def icon(name):
    return Image.open(io.BytesIO(base64.b64decode(ICONS[name])))


def when_text(when):
    return f"{when:%b} {when.day}, {when.year} at {when.hour % 12 or 12}:{when:%M %p}"


def wrap(text, f, limit):
    lines = []
    for paragraph in text.splitlines():
        line = ""
        for word in paragraph.split():
            if line and width(f"{line} {word}", f) > limit:
                lines.append(line)
                line = word
            else:
                line = f"{line} {word}".strip()
        if line:
            lines.append(line)
    return lines


def ounces_text(payload, metric):
    kind = payload.get("drinkType") or ""
    oz = payload.get("drinkOunces") or OUNCES.get(kind) or SIZES.get(kind.split(" ")[-1])
    if not oz:
        return ""
    if metric:
        return f"{round(oz * 29.5735)} mL"
    return f"{round(oz, 1):g} oz"


def make_card(photo_path, payload, when, username, logo, metric):
    with Image.open(photo_path) as src:
        im = ImageOps.fit(ImageOps.exif_transpose(src).convert("RGB"), (W, H), Image.LANCZOS).convert("RGBA")

    # Darken for readability: the app's four-stop gradient.
    stops = [0.4, 0.15, 0.4, 0.9]
    shade = Image.new("L", (1, H))
    for y in range(H):
        t = y / (H - 1) * 3
        i = min(int(t), 2)
        shade.putpixel((0, y), round(255 * (stops[i] + (stops[i + 1] - stops[i]) * (t - i))))
    tint(im, 0, 0, shade.resize((W, H)), (0, 0, 0), 1)

    if logo:
        f = font("round", 48, 700)
        total = 80 + 18 + f.getlength("FridgeCig")
        x, y = (W - total) / 2, 100
        tint(im, x - 32, y - 20, rounded((total + 64, 120), 60), (0, 0, 0), 0.3)
        app = icon("app").convert("RGBA").resize((80, 80), Image.LANCZOS)
        app.putalpha(rounded((80, 80), 18))
        im.alpha_composite(app, (round(x), y))
        draw_text(im, x + 98, y + 40, "FridgeCig", f)

    # Measure the info card first, since it grows upwards from the bottom.
    left, right, pad, gap = 48, W - 48, 36, 24
    rating = RATINGS.get(payload.get("drinkRating"))
    edition = payload.get("drinkSpecialEdition")
    edition = EDITION_NAMES.get(edition, edition)
    note_font = font("italic", 22, 500)
    note = wrap(f"\"{payload['drinkNote'].strip()}\"", note_font, right - left - pad * 2) \
        if (payload.get("drinkNote") or "").strip() else []
    rows = [84] + ([52] if rating or edition else []) + ([27 * len(note)] if note else []) + [26]
    height = pad * 2 + sum(rows) + gap * (len(rows) - 1)
    top = H - 100 - height

    # Frosted glass
    mask = rounded((right - left, height), 28)
    box = (left, top, right, top + height)
    im.paste(im.filter(ImageFilter.GaussianBlur(30)).crop(box), (left, top), mask)
    tint(im, left, top, mask, (40, 40, 42), 0.55)
    tint(im, left, top, rounded((right - left, height), 28, line=1.5), WHITE, 0.3)

    x, y, end = left + pad, top + pad, right - pad
    kind = payload.get("drinkType") or "Drink"
    tint(im, x, y + 2, rounded((80, 80), 40), WHITE, 0.25)
    if edition:
        tint(im, x + 20, y + 22, star(40, 4), WHITE, 1)
    else:
        name = DRINK_ICONS.get(kind) or ("fountain-cup" if kind.startswith("Fountain") else None)
        if name:
            tint(im, x + 19, y + 21, icon(name).convert("L").resize((42, 42), Image.LANCZOS), WHITE, 1)
        else:  # McDonald's, Chick-fil-A, 7-Eleven, Sonic, Freestyle: a letter in a circle
            tint(im, x + 20, y + 22, rounded((40, 40), 20), WHITE, 1)
            f = font("round", 26, 700)
            draw_text(im, x + 40 - f.getlength(kind[0]) / 2, y + 42, kind[0], f, (90, 90, 90))
    brand = "RC" if payload.get("strayed") else BRANDS.get(payload.get("drinkBrand"), "DC")
    draw_text(im, x + 100, y + 24, brand, font("round", 40, 700))
    draw_text(im, x + 100, y + 68, kind, font("plain", 24, 600), alpha=0.9)
    size = ounces_text(payload, metric)
    if size:
        f = font("round", 32, 700)
        w = f.getlength(size) + 40
        tint(im, end - w, y + 11, rounded((w, 62), 31), WHITE, 0.25)
        draw_text(im, end - w + 20, y + 42, size, f)
    y += rows[0] + gap

    if rating or edition:
        px = x
        if rating:
            f = font("round", 26, 700)
            w = 18 + 26 + 10 + f.getlength(rating[0]) + 18
            tint(im, px, y, rounded((w, 52), 26), rating[1], 0.3)
            tint(im, px + 18, y + 13, star(26, 5), rating[1], 1)
            draw_text(im, px + 54, y + 26, rating[0], f)
            px += w + 16
        if edition:
            f = font("plain", 22, 600)
            w = 16 + 22 + 8 + f.getlength(edition) + 16
            tint(im, px, y + 2, rounded((w, 48), 24), (255, 204, 0), 0.2)
            tint(im, px + 16, y + 15, star(22, 4), (255, 204, 0), 1)
            draw_text(im, px + 46, y + 26, edition, f)
        y += 52 + gap

    for line in note:
        draw_text(im, x, y + 13, line, note_font, alpha=0.9)
        y += 27
    if note:
        y += gap

    draw_text(im, x, y + 13, when_text(when), font("plain", 20, 600), alpha=0.8)
    if username:
        f = font("plain", 20, 700)
        draw_text(im, end - width(f"@{username}", f), y + 13, f"@{username}", f)
    return im.convert("RGB")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--key-id", required=True)
    p.add_argument("--key", required=True, help="private key .pem")
    who = p.add_mutually_exclusive_group(required=True)
    who.add_argument("--friend-code")
    who.add_argument("--user-id")
    p.add_argument("--env", default="production", choices=["production", "development"])
    p.add_argument("--out", default="FridgeCigPhotos")
    p.add_argument("--cards", action="store_true", help="also make share cards")
    p.add_argument("--no-logo", action="store_true", help="cards without the FridgeCig logo")
    p.add_argument("--no-username", action="store_true", help="cards without your username")
    p.add_argument("--metric", action="store_true", help="mL instead of oz on cards")
    args = p.parse_args()
    if args.cards and Image is None:
        sys.exit("--cards needs Pillow. Install it with: pip install pillow")

    field, wanted = ("userID", args.user_id) if args.user_id else ("friendCode", args.friend_code.upper())
    profile = next(query(args, "UserProfile", field, wanted), None)
    if not profile and not args.user_id:
        sys.exit("No profile has that friend code.")
    user = args.user_id or value(profile, "userID")
    username = None
    if profile:
        username = value(profile, "username") or value(profile, "displayName")
        print(f"Found {value(profile, 'displayName')}")

    photos, payloads = {}, {}
    for rec in query(args, "ActivityItem", "userID", user):
        try:
            payload = json.loads(value(rec, "payloadJSON") or "{}")
        except ValueError:
            continue
        name = payload.get("photoURL")
        # "sb:<path>" references are Supabase photos, not CloudKit records.
        if name and not name.startswith("sb:"):
            photos[name] = (value(rec, "timestamp") or 0) / 1000
            payloads[name] = payload
    print(f"{len(photos)} posts with photos")

    os.makedirs(args.out, exist_ok=True)
    on_disk = []
    names, saved, skipped, failed = sorted(photos, key=photos.get), 0, 0, 0
    for name in names:
        when = datetime.fromtimestamp(photos[name])
        safe = re.sub(r"[^A-Za-z0-9-]", "", name)
        dest = os.path.join(args.out, f"{when:%Y-%m-%d_%H%M%S}_{safe}.jpg")
        if os.path.exists(dest):
            skipped += 1
            on_disk.append((name, dest))
            continue
        # Looked up one at a time so the download link is always fresh.
        rec = call(args, "records/lookup", {"records": [{"recordName": name}]})["records"][0]
        url = (value(rec, "photo") or {}).get("downloadURL")
        if not url:
            print(f"  no photo for {name}: {rec.get('serverErrorCode', 'missing asset')}")
            failed += 1
            continue
        try:
            with urllib.request.urlopen(url.replace("${f}", "photo.jpg"), timeout=120) as r:
                data = r.read()
        except OSError as e:
            print(f"  download failed for {name}: {e}")
            failed += 1
            continue
        with open(dest + ".part", "wb") as f:
            f.write(data)
        os.replace(dest + ".part", dest)
        os.utime(dest, (photos[name], photos[name]))
        saved += 1
        on_disk.append((name, dest))
        print(f"  {saved + skipped + failed}/{len(names)} {os.path.basename(dest)}")
    print(f"Saved {saved}, already had {skipped}, failed {failed}. Folder: {os.path.abspath(args.out)}")

    if args.cards:
        folder, made = os.path.join(args.out, "Cards"), 0
        os.makedirs(folder, exist_ok=True)
        for name, path in on_disk:
            try:
                card = make_card(path, payloads[name], datetime.fromtimestamp(photos[name]),
                                 None if args.no_username else username, not args.no_logo, args.metric)
            except OSError as e:
                print(f"  couldn't make a card from {os.path.basename(path)}: {e}")
                continue
            card.save(os.path.join(folder, os.path.basename(path)), quality=95)
            made += 1
            print(f"  card {made}/{len(on_disk)}")
        print(f"Made {made} cards. Folder: {os.path.abspath(folder)}")


if __name__ == "__main__":
    main()
