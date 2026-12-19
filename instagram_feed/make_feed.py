from PIL import Image, ImageDraw, ImageFont
import os

ROOT = '/Users/tlskals/ProjectT'
SHOTS = f'{ROOT}/store_screenshots_v2/appstore_iPhone_6.7_1290x2796'
OUT = f'{ROOT}/instagram_feed'
os.makedirs(OUT, exist_ok=True)

W, H = 1080, 1350
OY = 0      # top offset (story safe zone)
BOT = 72    # bottom margin
SUF = ''
CARD3_W = 740
BG = '#111214'
LIME = '#C6F432'
WHITE = '#FFFFFF'
GREY = '#A3A6AD'
FONT = '/System/Library/Fonts/AppleSDGothicNeo.ttc'


def f(size, w='bold'):
    return ImageFont.truetype(FONT, size, index={'reg': 0, 'med': 2, 'semi': 4, 'bold': 6}[w])


ICON = Image.open(f'{ROOT}/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png').convert('RGB')


def rounded(im, r):
    m = Image.new('L', im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, im.size[0] - 1, im.size[1] - 1), radius=r, fill=255)
    return m


def base():
    img = Image.new('RGB', (W, H), BG)
    d = ImageDraw.Draw(img)
    # brand top-left
    ic = ICON.resize((60, 60), Image.LANCZOS)
    img.paste(ic, (72, 64 + OY), rounded(ic, 15))
    d.text((148, 72 + OY), '같이타요', font=f(36), fill=WHITE)
    return img, d


def lines(d, x, y, items, gap=14):
    for text, font, color in items:
        d.text((x, y), text, font=font, fill=color)
        bb = d.textbbox((x, y), text, font=font)
        y = bb[3] + gap
    return y


def shot_card(img, name, crop_bottom, top, width=936, highlight=None, crop_top=150):
    s = Image.open(f'{SHOTS}/{name}').convert('RGB')
    # drop the status bar area, keep app content
    s = s.crop((0, crop_top, s.width, crop_bottom))
    scale = width / s.width
    s = s.resize((width, int(s.height * scale)), Image.LANCZOS)
    x = (W - width) // 2
    avail = H - top - BOT
    if s.height > avail:
        s = s.crop((0, 0, width, avail))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x - 3, top - 3, x + width + 2, top + s.height + 2), radius=43, outline='#2A2C30', width=3)
    img.paste(s, (x, top), rounded(s, 40))
    if highlight:
        hx0, hy0, hx1, hy1 = highlight
        def m(px, py):
            return (x + px * scale, top + (py - crop_top) * scale)
        a = m(hx0, hy0); b = m(hx1, hy1)
        d.rounded_rectangle((a[0] - 8, a[1] - 8, b[0] + 8, b[1] + 8), radius=60, outline=LIME, width=6)


def build():
    global ICON
    img, d = base()
    y = lines(d, 72, 200 + OY, [
        ('같이 타면,', f(78), WHITE),
        ('더 재밌으니까', f(78), LIME),
    ], gap=10)
    y = lines(d, 72, y + 18, [
        ('서로 찍어주면 내 자세도 볼 수 있어요.', f(36, 'semi'), WHITE),
    ], gap=22)
    y = lines(d, 72, y, [
        ('날짜·실력·스타일 맞는 메이트를 7일 앞까지 미리 찾고,', f(29, 'med'), GREY),
        ('처음이라면 뉴비존에서 입문자끼리, 또는 일일스승과 함께.', f(29, 'med'), GREY),
    ], gap=10)
    # 뉴비존 chip in original px: approx (240,565)-(497,682)
    shot_card(img, '01_ride_posts.png', 1110, y + 40, highlight=(240, 567, 497, 682))
    img.save(f'{OUT}/{SUF}01_ride_posts.png')

    # 2. 4인 매칭
    img, d = base()
    y = lines(d, 72, 200 + OY, [
        ('스키장만 고르면,', f(78), WHITE),
        ('4명이 모여요', f(78), LIME),
    ], gap=10)
    y = lines(d, 72, y + 18, [
        ('서로 프로필을 확인하고,', f(36, 'semi'), WHITE),
        ('모두 수락하면 대화방이 열려요.', f(36, 'semi'), WHITE),
    ], gap=10)
    shot_card(img, '02_4p_matching.png', 1420, y + 50, crop_top=395)
    img.save(f'{OUT}/{SUF}02_4p_matching.png')

    # 3. 스키장 정보
    img, d = base()
    y = lines(d, 72, 200 + OY, [
        ('오늘 설질,', f(78), WHITE),
        ('출발 전에 확인', f(78), LIME),
    ], gap=10)
    y = lines(d, 72, y + 18, [
        ('13개 스키장 날씨 · 오픈 슬로프 · 5일 예보 · 웹캠', f(34, 'semi'), WHITE),
    ], gap=10)
    shot_card(img, '04_resort_detail.png', 1548, y + 50, crop_top=190, width=CARD3_W)
    img.save(f'{OUT}/{SUF}03_resort_info.png')

    # 4. 개발자 이야기
    img, d = base()
    d2 = d
    tf = f(104)
    x = 72; y = 210 + OY
    d2.text((x, y), '광고', font=tf, fill=WHITE); x += d2.textlength('광고 ', font=tf) + 6
    bb = d2.textbbox((0, y), '광고', font=tf); top_, bot_ = bb[1] + 6, bb[3] - 6; sz = bot_ - top_
    d2.line((x, top_, x + sz, bot_), fill=LIME, width=20); d2.line((x, bot_, x + sz, top_), fill=LIME, width=20)
    x = 72; y = 340 + OY
    d2.text((x, y), '결제', font=tf, fill=WHITE); x += d2.textlength('결제 ', font=tf) + 6
    bb = d2.textbbox((0, y), '결제', font=tf); top_, bot_ = bb[1] + 6, bb[3] - 6; sz = bot_ - top_
    d2.line((x, top_, x + sz, bot_), fill=LIME, width=20); d2.line((x, bot_, x + sz, top_), fill=LIME, width=20)
    body = f(37, 'med')
    strong = f(37, 'bold')
    y = 520 + OY
    TXT = '#E6E6E2'
    paras = [
        [('매번 혼자 가던 스키장,', body, TXT),
         ('누군가와 함께 탄 그날의 즐거움을', strong, WHITE),
         ('잊을 수가 없었어요.', body, TXT)],
        [('그래서 만들었어요.', strong, WHITE),
         ('저도 이 앱을 쓰는 한 명의 사용자라서', body, TXT),
         ('광고도 결제도 넣지 않았고,', body, TXT),
         ('앞으로도 넣지 않을 거예요.', strong, LIME)],
        [('서버비와 광고비는 왁싱 알바로 충당하고 있어요.', body, TXT)],
    ]
    for p in paras:
        for ln, fnt, col in p:
            d.text((72, y), ln, font=fnt, fill=col); y += 56
        y += 32
    d.text((72, y + 6), '— 같이타요 개발자', font=f(30, 'med'), fill=GREY)
    # footer
    d.line((72, H - BOT - 88, W - 72, H - BOT - 88), fill='#2A2C30', width=2)
    ic = ICON.resize((72, 72), Image.LANCZOS)
    img.paste(ic, (72, H - BOT - 52), rounded(ic, 18))
    d.text((164, H - BOT - 50), '같이타요', font=f(36), fill=WHITE)
    d.text((164, H - BOT - 4), '앱스토어 · 플레이스토어에서 "같이타요" 검색', font=f(28, 'med'), fill=GREY)
    img.save(f'{OUT}/{SUF}04_developer_story.png')


build()
# story / reels 9:16 — keep top 270px and bottom ~270px clear of Instagram UI
W, H = 1080, 1920
OY = 250
BOT = 300
SUF = 'story_'
CARD3_W = 860
build()
print('ok')
