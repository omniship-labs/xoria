"""The little land pictures for Xoria's widgets (tools/widgets/make_pictures.py).

Each land is a small floating island showing the one thing it is known for,
drawn as plain SVG in code: svg(name, size). world(size) joins the nine as one
board, with the meltwater river from the top land through the middle one, east
into the cove and south to the jungle falls. Board order: top row left to
right, then the middle and bottom rows (game/world/land_art.gd LANDS).
"""
import math
import re
# Land tiles: a floating island block per land, one hero feature each. viewBox 100x100.
def base(top, side, side2, extra=''):
    return (f'<path d="M14 40 L86 40 L84 82 Q82 92 72 92 L60 92 L54 98 L46 92 L28 92 Q18 92 16 82 Z" fill="{side}"/>'
            f'<path d="M16 70 L84 70 L83 82 Q81 90 72 90 L28 90 Q19 90 17 82 Z" fill="{side2}" opacity="0.55"/>'
            f'<rect x="8" y="12" width="84" height="64" rx="18" fill="{top}"/>' + extra)
def pine(x,y,s=1):
    return (f'<g transform="translate({x} {y}) scale({s})"><rect x="-2" y="2" width="4" height="8" rx="1.5" fill="#7a4b2a"/>'
            '<path d="M0 -22 L10 -8 L5 -8 L13 3 L-13 3 L-5 -8 L-10 -8 Z" fill="#2f7a4a"/>'
            '<path d="M0 -22 L10 -8 L5 -8 L13 3 L0 3 Z" fill="#256640"/></g>')
def blob(x,y,r,c,c2):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}"/><circle cx="{x-r*0.3}" cy="{y-r*0.3}" r="{r*0.45}" fill="{c2}"/>'
T = {}
T['pine_wood'] = base('#8fcf74','#9a6a44','#6e4a2e', pine(30,50,1.1)+pine(52,40,1.35)+pine(72,54,1.0)+pine(46,64,0.8)+'<circle cx="22" cy="68" r="2" fill="#f2d16b"/><circle cx="80" cy="30" r="2" fill="#f2d16b"/>')
T['snowy_ridge'] = base('#f4f7fb','#8fa6bf','#6c819b',
  '<path d="M18 66 L40 26 L52 44 L62 30 L84 66 Z" fill="#c9d6e6"/>'
  '<path d="M40 26 L52 44 L46 50 L40 42 L34 50 L30 46 Z" fill="#ffffff"/>'
  '<path d="M62 30 L72 46 L66 50 L62 44 L57 48 Z" fill="#ffffff"/>'
  '<path d="M40 26 L52 44 L62 30 L84 66 L56 66 Z" fill="#a9bcd3" opacity="0.6"/>'
  '<circle cx="24" cy="30" r="1.6" fill="#fff"/><circle cx="80" cy="22" r="1.6" fill="#fff"/><circle cx="70" cy="70" r="1.6" fill="#fff"/>')
T['cliff_falls'] = base('#9bd37f','#8a7b6a','#655748',
  '<rect x="22" y="24" width="18" height="30" rx="7" fill="#a89a88"/><rect x="22" y="24" width="18" height="10" rx="5" fill="#7fbf63"/>'
  '<rect x="62" y="30" width="16" height="22" rx="6" fill="#a89a88"/><rect x="62" y="30" width="16" height="8" rx="4" fill="#7fbf63"/>'
  '<path d="M46 20 Q52 40 50 76 L58 76 Q60 40 54 20 Z" fill="#6cc6ee"/>'
  '<rect x="48" y="70" width="12" height="26" rx="5" fill="#8fd8f5"/><circle cx="54" cy="96" r="5" fill="#d8f3fd"/>'
  '<circle cx="47" cy="94" r="3" fill="#d8f3fd"/><circle cx="61" cy="95" r="3" fill="#d8f3fd"/>')
T['rust_wastes'] = base('#f0c98a','#b9814c','#8e5f35',
  '<path d="M8 52 Q30 40 50 52 T92 50 L92 58 Q70 66 50 60 T8 62 Z" fill="#e3b06e"/>'
  '<g transform="translate(34 36)"><circle r="11" fill="#c0643a"/><g fill="#c0643a">'
  + ''.join(f'<rect x="-3" y="-15" width="6" height="7" rx="1.5" transform="rotate({a})"/>' for a in range(0,360,45)) +
  '</g><circle r="4.5" fill="#f0c98a"/></g>'
  '<g transform="translate(66 52) rotate(-28)"><rect x="-18" y="-5" width="36" height="10" rx="5" fill="#8f9aa3"/><rect x="-20" y="-7" width="6" height="14" rx="2" fill="#6f7a83"/><rect x="14" y="-7" width="6" height="14" rx="2" fill="#6f7a83"/><rect x="-14" y="-4" width="28" height="2.5" rx="1" fill="#b7c0c7"/></g>')
T['village_green'] = base('#a7d98a','#9a6a44','#6e4a2e',
  '<rect x="16" y="20" width="30" height="22" rx="5" fill="#d9c06a"/><rect x="16" y="46" width="30" height="22" rx="5" fill="#8cc46c"/><rect x="50" y="46" width="34" height="22" rx="5" fill="#c9a35a"/>'
  '<path d="M14 44 L86 44" stroke="#6cc6ee" stroke-width="3.5" stroke-linecap="round"/><path d="M48 18 L48 70" stroke="#6cc6ee" stroke-width="3.5" stroke-linecap="round"/>'
  + ''.join(f'<path d="M{20+i*6} 24 L{20+i*6} 38" stroke="#b89a44" stroke-width="1.6" stroke-linecap="round"/>' for i in range(5)) +
  '<path d="M60 40 L64 18 L72 18 L76 40 Z" fill="#f4e6cf"/><path d="M58 20 L68 10 L78 20 Z" fill="#c0643a"/>'
  '<g transform="translate(68 20)" stroke="#7a4b2a" stroke-width="2.4" stroke-linecap="round"><path d="M-12 -12 L12 12"/><path d="M12 -12 L-12 12"/></g>'
  '<rect x="65" y="30" width="6" height="10" rx="2" fill="#7a4b2a"/>')
T['pirate_cove'] = base('#f3dc9e','#b9814c','#8e5f35',
  '<rect x="16" y="20" width="68" height="48" rx="20" fill="#4fb6dd"/><rect x="22" y="26" width="56" height="36" rx="16" fill="#6fd0ef"/>'
  '<path d="M36 52 L64 52 L60 60 L40 60 Z" fill="#8a5a34"/><rect x="49" y="28" width="2.5" height="25" fill="#5a3a22"/>'
  '<path d="M51.5 30 L66 46 L51.5 46 Z" fill="#fff8ee"/><path d="M49 32 L38 46 L49 46 Z" fill="#f4e6cf"/>'
  '<path d="M51.5 28 L58 30 L51.5 32 Z" fill="#d9534f"/>'
  '<path d="M26 40 q3 -2 6 0" stroke="#fff" stroke-width="1.4" fill="none" stroke-linecap="round"/><path d="M68 56 q3 -2 6 0" stroke="#fff" stroke-width="1.4" fill="none" stroke-linecap="round"/>'
  '<g transform="translate(80 22)"><rect x="-1" y="0" width="2.5" height="10" fill="#7a4b2a"/><path d="M0 0 q-7 -2 -9 3 M0 0 q7 -2 9 3 M0 0 q-4 -6 -8 -4 M0 0 q4 -6 8 -4" stroke="#2f9a5a" stroke-width="2.4" fill="none" stroke-linecap="round"/></g>')
T['blossom_hills'] = base('#b7e08f','#9a6a44','#6e4a2e',
  '<path d="M8 58 Q30 38 52 56 T92 52 L92 60 Q92 76 74 76 L26 76 Q8 76 8 60 Z" fill="#9ccf78"/>'
  '<rect x="31" y="40" width="3.5" height="14" rx="1.5" fill="#7a4b2a"/>' + blob(33,34,12,'#f6a9c6','#fcd3e2') +
  '<rect x="63" y="34" width="3.5" height="16" rx="1.5" fill="#7a4b2a"/>' + blob(65,28,13,'#f18fb5','#fbc6da') +
  '<circle cx="50" cy="62" r="1.8" fill="#f6a9c6"/><circle cx="20" cy="64" r="1.6" fill="#f6a9c6"/><circle cx="80" cy="62" r="1.8" fill="#f6a9c6"/><circle cx="46" cy="22" r="1.6" fill="#f6a9c6"/>')
T['jungle_falls'] = base('#6fc06a','#8a7b6a','#655748',
  '<path d="M30 60 L54 14 L80 60 Z" fill="#7d8f86"/><path d="M54 14 L62 28 L56 30 L52 26 L48 30 Z" fill="#a7b6ae"/>'
  '<path d="M55 30 Q57 46 56 64 L61 64 Q62 46 59 30 Z" fill="#8fd8f5"/>'
  + blob(22,58,10,'#2f9a4a','#4fb860') + blob(36,64,9,'#268a42','#45ad58') + blob(78,62,10,'#2f9a4a','#4fb860') + blob(66,68,8,'#268a42','#45ad58') + blob(20,40,7,'#268a42','#45ad58') +
  '<ellipse cx="58" cy="68" rx="7" ry="3" fill="#bfeefe"/>')
T['standing_stones'] = base('#9fd07f','#8a7b6a','#655748',
  '<ellipse cx="50" cy="46" rx="30" ry="20" fill="#8cc46c"/>'
  + ''.join(f'<rect x="{50+26*math.cos(a)-4:.1f}" y="{44+16*math.sin(a)-12:.1f}" width="8" height="14" rx="3" fill="#a8b0b5"/><rect x="{50+26*math.cos(a)-4:.1f}" y="{44+16*math.sin(a)-12:.1f}" width="3" height="14" rx="1.5" fill="#c9d0d4"/>' for a in [i*0.785+0.4 for i in range(8)] if True) +
  '<rect x="45" y="34" width="10" height="16" rx="3" fill="#959ea4"/><rect x="45" y="34" width="4" height="16" rx="2" fill="#b6bec3"/>')
NAMES = ["pine_wood","snowy_ridge","cliff_falls","rust_wastes","village_green","pirate_cove","blossom_hills","jungle_falls","standing_stones"]
LABELS = ["Pine wood","Snowy ridge","Cliff falls","Rust wastes","Village green","Pirate cove","Blossom hills","Jungle falls","Standing stones"]


N=[0]
def svg(name, size, label=None, extra_style=''):
    N[0]+=1; cid=f"lt{N[0]}"
    lab = f'role="img" aria-label="{label}"' if label else 'aria-hidden="true"'
    body=T[name]
    i=body.index('<rect x="8" y="12" width="84" height="64" rx="18"')
    j=body.index('/>',i)+2
    feat=body[j:]
    body=body[:j]+f'<clipPath id="{cid}"><rect x="8" y="12" width="84" height="64" rx="18"/></clipPath><g clip-path="url(#{cid})">'+feat+'</g>' if name in ('rust_wastes','blossom_hills') else body
    return f'<svg width="{size}" height="{size}" viewBox="0 0 100 100" {lab} style="display:block;overflow:visible;{extra_style}">{body}</svg>'


# The nine lands joined as one world.
K = 100/84
def parts(name):
    body = T[name]
    i = body.index('<rect x="8" y="12" width="84" height="64" rx="18"')
    j = body.index('/>', i) + 2
    top = re.search(r'fill="([^"]+)"', body[i:j]).group(1)
    return top, body[j:]
WN=[0]
def world(size, vb="0 0 300 300", label="The nine lands of Xoria, joined as one world"):
    WN[0]+=1; c=f"w{WN[0]}"
    out=[f'<svg width="{size}" height="{size}" viewBox="{vb}" role="img" aria-label="{label}" style="display:block;overflow:hidden">',
         f'<defs><clipPath id="{c}"><rect x="0" y="0" width="300" height="300" rx="34"/></clipPath><clipPath id="{c}r"><rect x="0" y="0" width="300" height="300"/></clipPath></defs>']
    out.append(f'<g clip-path="url(#{c})">')
    for i,n in enumerate(NAMES):
        x0,y0=(i%3)*100,(i//3)*100
        top,_=parts(n)
        out.append(f'<rect x="{x0}" y="{y0}" width="100" height="100" fill="{top}"/>')
    # soft seams: low hedges / paths between lands
    out.append('<path d="M100 0V300M200 0V300M0 100H300M0 200H300" stroke="rgba(60,40,20,0.18)" stroke-width="3" stroke-dasharray="2 5" stroke-linecap="round"/>')
    # rivers: snowy ridge meltwater -> village green -> cove (east) and jungle falls pool (south); cliff falls stream -> cove NE
    out.append('<path d="M150 70 C150 85 146 92 148 112 L148 150 L209 150" fill="none" stroke="#6cc6ee" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>')
    out.append('<path d="M148 150 L148 205 C148 235 160 250 159 276" fill="none" stroke="#6cc6ee" stroke-width="4" stroke-linecap="round"/>')
    for i,n in enumerate(NAMES):
        x0,y0=(i%3)*100,(i//3)*100
        _,feat=parts(n)
        if n in ('rust_wastes','blossom_hills'):
            feat=f'<g clip-path="url(#{c}r)">{feat}</g>'
        out.append(f'<g transform="translate({x0-8*K:.2f} {y0+12-12*K:.2f}) scale({K:.4f})">{feat}</g>')
    out.append('</g>')
    out.append('<rect x="1.5" y="1.5" width="297" height="297" rx="33" fill="none" stroke="rgba(255,248,238,0.25)" stroke-width="3"/>')
    out.append('</svg>')
    return ''.join(out)


# One land up close, for the iMessage game and the App Clip: a square piece of
# the joined world, as if zoomed into it, with no island block under it.
CN=[0]
def close(name, size):
    CN[0]+=1; c=f"c{CN[0]}"
    top, feat = parts(name)
    # The feature area (x 8-92, y 12-76) scaled to the full width and centred.
    dy = (100 - 64*K)/2 - 12*K
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 100 100" aria-hidden="true" style="display:block">'
            f'<defs><clipPath id="{c}"><rect width="100" height="100"/></clipPath>'
            f'<radialGradient id="{c}g" cx="50%" cy="45%" r="70%"><stop offset="60%" stop-color="#000" stop-opacity="0"/>'
            f'<stop offset="100%" stop-color="#000" stop-opacity="0.18"/></radialGradient></defs>'
            f'<g clip-path="url(#{c})"><rect width="100" height="100" fill="{top}"/>'
            f'<g transform="translate({-8*K:.2f} {dy:.2f}) scale({K:.4f})">{feat}</g>'
            f'<rect width="100" height="100" fill="url(#{c}g)"/></g></svg>')
