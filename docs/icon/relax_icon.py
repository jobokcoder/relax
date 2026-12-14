# Flat "peeking head" style: orange bg, big yellow cat head cropped at bottom, sleepy lids.
Y='#ffc21a'; LID='#6a3a06'
def ear(side, top=96):
    # rounded ear; side -1 left, +1 right
    if side<0: return f'M40 150 C 40 128 44 108 52 {top+2} C 55 {top-3} 60 {top-3} 64 {top} C 76 {top+8} 88 116 94 122 Z'
    return f'M160 150 C 160 128 156 108 148 {top+2} C 145 {top-3} 140 {top-3} 136 {top} C 124 {top+8} 112 116 106 122 Z'
def head(cy=188, r=80, top=96):
    return f'<path d="{ear(-1,top)}" fill="{Y}"/><path d="{ear(1,top)}" fill="{Y}"/><circle cx="100" cy="{cy}" r="{r}" fill="{Y}"/>'
def lids(y=150):
    return (f'<path d="M62 {y-3} Q76 {y+9} 90 {y+1}" stroke="{LID}" stroke-width="7" fill="none" stroke-linecap="round"/>'
            f'<path d="M110 {y+1} Q124 {y+9} 138 {y-3}" stroke="{LID}" stroke-width="7" fill="none" stroke-linecap="round"/>')
BG={'orange':('#ff7a1a','#ff4a12'),'brown':('#a4785d','#6f4b39'),'blue':('#6a8fbf','#3e5f8f'),'navy':('#3f5b86','#22344f')}
def frame(p, inner, size, label, bg='orange'):
    b0,b1=BG[bg]
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 200 200" role="img" aria-label="{label}"><defs>
<clipPath id="{p}sq"><rect width="200" height="200" rx="45"/></clipPath>
<linearGradient id="{p}bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{b0}"/><stop offset="1" stop-color="{b1}"/></linearGradient>
<linearGradient id="{p}gl" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".18"/><stop offset=".3" stop-color="#fff" stop-opacity="0"/></linearGradient>
</defs><g clip-path="url(#{p}sq)"><rect width="200" height="200" fill="url(#{p}bg)"/>{inner}<rect width="200" height="200" fill="url(#{p}gl)"/></g>
<rect x=".75" y=".75" width="198.5" height="198.5" rx="44.3" fill="none" stroke="rgba(255,255,255,.55)" stroke-width="1.5"/></svg>'''
def A(p,size=200,label='꼬리 감은 고양이'):
    tail=(f'<path d="M30 200 C 30 178 60 168 100 168 C 140 168 176 176 182 196 L182 200 Z" fill="#ffad0a"/>'
          f'<path d="M30 200 C 30 186 40 176 56 172 C 50 182 50 192 54 200 Z" fill="#fff4dc"/>')
    return frame(p, head()+lids()+tail, size, label)
def B(p,size=200,label='구름 아래 고양이'):
    cloud=('<g fill="#ffffff"><circle cx="72" cy="66" r="26"/><circle cx="102" cy="52" r="32"/><circle cx="134" cy="66" r="25"/>'
           '<rect x="48" y="62" width="108" height="34" rx="17"/></g><rect x="52" y="86" width="100" height="10" rx="5" fill="#ececec"/>')
    return frame(p, cloud+head(cy=196,r=78,top=104)+lids(156), size, label)
def C(p,size=200,label='노치 아래 고양이'):
    notch='<path d="M34 0H166C152 0 146 7 146 20V28C146 42 136 52 122 52H78C64 52 54 42 54 28V20C54 7 48 0 34 0Z" fill="#000"/>'
    return frame(p, notch+head(cy=190,r=80,top=98)+lids(152), size, label)

NOTCH='<path d="M34 0H166C152 0 146 7 146 20V28C146 42 136 52 122 52H78C64 52 54 42 54 28V20C54 7 48 0 34 0Z" fill="#000"/>'
CATS={'yellow':('#ffc21a','#ffad0a','#fff4dc','#6a3a06'),'black':('#141416','#2a2a2e','#ffffff','#ffd9b0'),'cream':('#fff4e6','#ffe0bf','#ffffff','#b5480e')}
def N(p,color='yellow',size=200,label='노치 아래 낮잠 자는 고양이',notch=True,dy=0,bg='orange'):
    y,t,tip,lid=CATS[color]
    g=(f'<g transform="translate(0,{dy})"><path d="{ear(-1,98)}" fill="{y}"/><path d="{ear(1,98)}" fill="{y}"/><circle cx="100" cy="190" r="80" fill="{y}"/>'
       f'<path d="M62 149 Q76 161 90 153" stroke="{lid}" stroke-width="7" fill="none" stroke-linecap="round"/>'
       f'<path d="M110 153 Q124 161 138 149" stroke="{lid}" stroke-width="7" fill="none" stroke-linecap="round"/></g>')
    tail=(f'<path d="M24 200 C 26 182 58 172 100 172 C 142 172 172 180 180 196 L180 200 Z" fill="{t}"/>'
          f'<path d="M24 200 C 25 188 36 179 52 175 C 46 184 46 193 50 200 Z" fill="{tip}"/>')
    return frame(p,(NOTCH if notch else '')+g+tail,size,label,bg)
