#!/usr/bin/env python3
"""
RadarCAT - Google Play Store Screenshot Generator (Multi-Language: CA, ES, EN)
Generates 5 promotional screenshot images per language for the Google Play Store
matching the Apple Liquid Crystal UI design language of RadarCAT.
"""

import os
import math
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np

# Canvas Configuration (Google Play Store 20:9 Standard)
WIDTH = 1080
HEIGHT = 2400

# Typography Settings
FONT_BOLD_PATH = "/usr/share/fonts/truetype/lato/Lato-Bold.ttf"
FONT_SEMIBOLD_PATH = "/usr/share/fonts/truetype/lato/Lato-Semibold.ttf"
FONT_MEDIUM_PATH = "/usr/share/fonts/truetype/lato/Lato-Medium.ttf"
FONT_REGULAR_PATH = "/usr/share/fonts/truetype/lato/Lato-Regular.ttf"

def get_font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except Exception:
        return ImageFont.load_default()

# Multi-Language Screenshot Slides Definitions
SLIDES = [
    {
        "source": "screenshots/Screenshot_20261014-202030_RadarCAT.png",
        "accent_primary": (0, 212, 255),    # Cyan
        "accent_secondary": (0, 122, 255),  # Electric Blue
        "glow_positions": [(200, 650), (880, 1100), (450, 1950)],
        "locales": {
            "ca": {
                "tag": "RADAR EN DIRECTE",
                "title": "Precipitació en temps real",
                "subtitle": "Imatges d'alta precisió i predicció nowcasting a 1 hora",
            },
            "es": {
                "tag": "RADAR EN DIRECTO",
                "title": "Precipitación en tiempo real",
                "subtitle": "Imágenes de alta precisión y predicción nowcasting a 1 hora",
            },
            "en": {
                "tag": "LIVE RADAR",
                "title": "Real-time precipitation",
                "subtitle": "High-precision radar imagery & 1-hour nowcasting forecast",
            },
        },
    },
    {
        "source": "screenshots/Screenshot_20261014-202919_RadarCAT.png",
        "accent_primary": (0, 122, 255),    # Electric Blue
        "accent_secondary": (0, 212, 255),  # Cyan
        "glow_positions": [(860, 620), (200, 1180), (620, 2000)],
        "locales": {
            "ca": {
                "tag": "CAPES I MAPES",
                "title": "Control total del mapa",
                "subtitle": "Satèl·lit EUMETSAT, mapes base i ajustos d'opacitat",
            },
            "es": {
                "tag": "CAPAS Y MAPAS",
                "title": "Control total del mapa",
                "subtitle": "Satélite EUMETSAT, mapas base y ajustes de opacidad",
            },
            "en": {
                "tag": "LAYERS & MAPS",
                "title": "Full map control",
                "subtitle": "EUMETSAT satellite, base maps & customizable opacity",
            },
        },
    },
    {
        "source": "screenshots/Screenshot_20261014-202936_RadarCAT.png",
        "accent_primary": (0, 190, 255),    # Sky Blue
        "accent_secondary": (138, 75, 255), # Purple
        "glow_positions": [(240, 680), (860, 1120), (360, 1900)],
        "locales": {
            "ca": {
                "tag": "PREFERITS",
                "title": "Els teus municipis al minut",
                "subtitle": "Seguiment de pluja immediat a les teves localitats clau",
            },
            "es": {
                "tag": "FAVORITOS",
                "title": "Tus municipios al minuto",
                "subtitle": "Seguimiento de lluvia al instante en tus localidades clave",
            },
            "en": {
                "tag": "FAVORITES",
                "title": "Your favorite locations",
                "subtitle": "Instant rain monitoring for your key towns and cities",
            },
        },
    },
    {
        "source": "screenshots/Screenshot_20261014-202942_RadarCAT.png",
        "accent_primary": (46, 170, 220),   # Telegram Cyan/Blue
        "accent_secondary": (230, 60, 120), # Social Pink/Magenta
        "glow_positions": [(820, 650), (220, 1220), (720, 1950)],
        "locales": {
            "ca": {
                "tag": "COMUNITAT",
                "title": "Participa i comparteix",
                "subtitle": "Envia fotos de tempestes al bot i xarxes socials",
            },
            "es": {
                "tag": "COMUNIDAD",
                "title": "Participa y comparte",
                "subtitle": "Envía fotos de tormentas al bot y redes sociales",
            },
            "en": {
                "tag": "COMMUNITY",
                "title": "Join and share",
                "subtitle": "Send storm photos to the bot and social channels",
            },
        },
    },
    {
        "source": "screenshots/Screenshot_20261014-202955_RadarCAT.png",
        "accent_primary": (255, 149, 0),    # Solar Amber
        "accent_secondary": (0, 212, 255),  # Cyan
        "glow_positions": [(220, 680), (860, 1150), (520, 1950)],
        "locales": {
            "ca": {
                "tag": "DADES METEOROLÒGIQUES",
                "title": "Estacions en temps real",
                "subtitle": "Gràfiques d'evolució, temperatura, humitat i vent",
            },
            "es": {
                "tag": "DATOS METEOROLÓGICOS",
                "title": "Estaciones en tiempo real",
                "subtitle": "Gráficas de evolución, temperatura, humedad y viento",
            },
            "en": {
                "tag": "WEATHER DATA",
                "title": "Live weather stations",
                "subtitle": "Detailed trends for temperature, humidity and wind",
            },
        },
    },
]


def create_aurora_background(slide_cfg):
    """Generates an atmospheric dark liquid crystal background with smooth radial aurora blooms."""
    gradient = Image.new("RGBA", (WIDTH, HEIGHT))
    draw_grad = ImageDraw.Draw(gradient)
    top_color = (8, 12, 20)
    bottom_color = (15, 23, 36)
    for y in range(HEIGHT):
        ratio = y / HEIGHT
        r = int(top_color[0] + (bottom_color[0] - top_color[0]) * ratio)
        g = int(top_color[1] + (bottom_color[1] - top_color[1]) * ratio)
        b = int(top_color[2] + (bottom_color[2] - top_color[2]) * ratio)
        draw_grad.line([(0, y), (WIDTH, y)], fill=(r, g, b, 255))

    glow_layer = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow_layer)

    prim_col = slide_cfg["accent_primary"]
    sec_col = slide_cfg["accent_secondary"]
    positions = slide_cfg["glow_positions"]

    # Glow 1: Primary Accent
    p1 = positions[0]
    r1 = 600
    glow_draw.ellipse([p1[0]-r1, p1[1]-r1, p1[0]+r1, p1[1]+r1], fill=(*prim_col, 55))

    # Glow 2: Secondary Accent
    p2 = positions[1]
    r2 = 650
    glow_draw.ellipse([p2[0]-r2, p2[1]-r2, p2[0]+r2, p2[1]+r2], fill=(*sec_col, 50))

    # Glow 3: Ambient Deep Violet/Indigo
    p3 = positions[2]
    r3 = 700
    glow_draw.ellipse([p3[0]-r3, p3[1]-r3, p3[0]+r3, p3[1]+r3], fill=(88, 50, 180, 42))

    # Heavy Gaussian blur for liquid light dispersion
    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(150))
    base = Image.alpha_composite(gradient, glow_layer)

    # Atmospheric vignette
    vignette = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    v_draw = ImageDraw.Draw(vignette)
    v_draw.rectangle([0, 0, WIDTH, HEIGHT], outline=(0, 0, 0, 75), width=35)
    vignette = vignette.filter(ImageFilter.GaussianBlur(30))
    base = Image.alpha_composite(base, vignette)

    return base


def draw_liquid_pill_tag(base_img, text, center_x, center_y, accent_color):
    """Draws a floating translucent liquid glass pill tag with glowing dot and specular rim."""
    font = get_font(FONT_BOLD_PATH, 25)
    bbox = font.getbbox(text)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]

    pad_x = 26
    pad_y = 11
    pill_w = text_w + pad_x * 2 + 18
    pill_h = text_h + pad_y * 2
    x0 = center_x - pill_w // 2
    y0 = center_y - pill_h // 2
    x1 = x0 + pill_w
    y1 = y0 + pill_h
    radius = pill_h // 2

    pill_layer = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    pl_draw = ImageDraw.Draw(pill_layer)
    
    # Translucent glass fill with accent tint
    pl_draw.rounded_rectangle([x0, y0, x1, y1], radius=radius, fill=(*accent_color, 40))
    
    # Specular rim border
    pl_draw.rounded_rectangle([x0, y0, x1, y1], radius=radius, outline=(255, 255, 255, 130), width=1)
    
    # Glowing accent indicator dot
    dot_r = 5
    dot_x = x0 + 20
    dot_y = center_y
    pl_draw.ellipse([dot_x-dot_r, dot_y-dot_r, dot_x+dot_r, dot_y+dot_r], fill=(*accent_color, 255))
    pl_draw.ellipse([dot_x-dot_r-3, dot_y-dot_r-3, dot_x+dot_r+3, dot_y+dot_r+3], outline=(*accent_color, 140), width=1)

    # Text inside pill
    text_x = dot_x + dot_r + 12
    text_y = center_y - text_h // 2 - bbox[1]
    pl_draw.text((text_x, text_y), text, font=font, fill=(*accent_color, 255))

    return Image.alpha_composite(base_img, pill_layer)


def draw_decorative_divider(base_img, center_x, center_y, accent_color, width=460):
    """
    Draws a sleek, minimalist Apple Liquid Crystal horizontal light beam
    with smooth cosine gradient falloff and radiant accent glow.
    """
    layer = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    half_w = width // 2

    for x in range(-half_w, half_w):
        ratio = abs(x) / half_w
        # Smooth cosine fade from 1.0 at center to 0.0 at edges
        fade = 0.5 * (1.0 + math.cos(math.pi * ratio))
        alpha = int(220 * (fade ** 1.2))
        if alpha > 0:
            draw.point((center_x + x, center_y), fill=(255, 255, 255, alpha))
            draw.point((center_x + x, center_y + 1), fill=(*accent_color, int(alpha * 0.75)))

    # Soft luminous bloom behind the beam
    glow_layer = layer.filter(ImageFilter.GaussianBlur(5))
    base = Image.alpha_composite(base_img, glow_layer)
    base = Image.alpha_composite(base, layer)
    return base


def draw_header_texts(img, slide_cfg, locale_key):
    """Draws the title, subtitle, and light beam divider with optimal optical balance."""
    loc = slide_cfg["locales"][locale_key]

    # 1. Glass Tag Pill
    tag_center_y = 145
    img = draw_liquid_pill_tag(img, loc["tag"], WIDTH // 2, tag_center_y, slide_cfg["accent_primary"])

    # 2. Main Title (Starts at 76px, adjusts to 72px if too wide)
    title_text = loc["title"]
    title_size = 76
    title_font = get_font(FONT_BOLD_PATH, title_size)
    bbox = title_font.getbbox(title_text)
    if (bbox[2] - bbox[0]) > 900:
        title_size = 72
        title_font = get_font(FONT_BOLD_PATH, title_size)
        bbox = title_font.getbbox(title_text)

    title_w = bbox[2] - bbox[0]
    title_y = 210
    title_x = (WIDTH - title_w) // 2

    # Title luminescence glow
    glow_text_layer = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow_text_layer)
    glow_draw.text((title_x, title_y), title_text, font=title_font, fill=(255, 255, 255, 130))
    glow_text_layer = glow_text_layer.filter(ImageFilter.GaussianBlur(14))
    img = Image.alpha_composite(img, glow_text_layer)

    # Crisp title text
    text_layer = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    draw = ImageDraw.Draw(text_layer)
    draw.text((title_x, title_y), title_text, font=title_font, fill=(255, 255, 255, 255))

    # 3. Subtitle (Starts at 36px, adjusts to 34px if needed)
    sub_text = loc["subtitle"]
    sub_size = 36
    sub_font = get_font(FONT_MEDIUM_PATH, sub_size)
    s_bbox = sub_font.getbbox(sub_text)
    if (s_bbox[2] - s_bbox[0]) > 930:
        sub_size = 34
        sub_font = get_font(FONT_MEDIUM_PATH, sub_size)
        s_bbox = sub_font.getbbox(sub_text)

    sub_y = title_y + (bbox[3] - bbox[1]) + 28
    sw = s_bbox[2] - s_bbox[0]
    sx = (WIDTH - sw) // 2
    draw.text((sx, sub_y), sub_text, font=sub_font, fill=(182, 198, 218, 255))

    img = Image.alpha_composite(img, text_layer)

    # 4. Liquid Crystal Decorative Divider Beam
    divider_y = sub_y + (s_bbox[3] - s_bbox[1]) + 28
    img = draw_decorative_divider(img, WIDTH // 2, divider_y, slide_cfg["accent_primary"], width=460)

    return img, divider_y


def render_device_mockup(screenshot_path):
    """
    Renders a photo-realistic smartphone mockup containing the screenshot
    with prominent camera module, continuous squircle bevels, specular reflections, and soft shadows.
    """
    if not os.path.exists(screenshot_path):
        raise FileNotFoundError(f"Screenshot file not found: {screenshot_path}")

    src_img = Image.open(screenshot_path).convert("RGBA")
    
    # Device dimensions (reduced size for better breathing room)
    SCREEN_W = 760
    src_w, src_h = src_img.size
    SCREEN_H = int(round(SCREEN_W * (src_h / src_w)))
    
    BEZEL = 16
    DEV_W = SCREEN_W + BEZEL * 2
    DEV_H = SCREEN_H + BEZEL * 2
    DEV_RADIUS = 50
    SCREEN_RADIUS = 36

    # 1. Resize screenshot with Lanczos antialiasing
    screen_resized = src_img.resize((SCREEN_W, SCREEN_H), Image.Resampling.LANCZOS)

    # 2. Diagonal glass reflection sheen
    glare_layer = Image.new("RGBA", (SCREEN_W, SCREEN_H), (0, 0, 0, 0))
    glare_draw = ImageDraw.Draw(glare_layer)
    
    # Soft broad beam
    glare_poly = [
        (-100, 0),
        (SCREEN_W + 100, 0),
        (SCREEN_W + 100, int(SCREEN_H * 0.40)),
        (-100, int(SCREEN_H * 0.12)),
    ]
    glare_draw.polygon(glare_poly, fill=(255, 255, 255, 8))
    
    # Sharper specular beam
    beam_poly = [
        (-50, int(SCREEN_H * 0.05)),
        (int(SCREEN_W * 0.75), 0),
        (int(SCREEN_W * 0.85), 0),
        (-50, int(SCREEN_H * 0.14)),
    ]
    glare_draw.polygon(beam_poly, fill=(255, 255, 255, 12))
    glare_layer = glare_layer.filter(ImageFilter.GaussianBlur(18))

    # Composite glare onto screen
    screen_with_glare = Image.alpha_composite(screen_resized, glare_layer)

    # 3. Create screen rounded-corner mask
    screen_mask = Image.new("L", (SCREEN_W, SCREEN_H), 0)
    mask_draw = ImageDraw.Draw(screen_mask)
    mask_draw.rounded_rectangle([0, 0, SCREEN_W, SCREEN_H], radius=SCREEN_RADIUS, fill=255)

    # 4. Assemble Device Chassis
    device_img = Image.new("RGBA", (DEV_W, DEV_H), (0, 0, 0, 0))
    dev_draw = ImageDraw.Draw(device_img)

    # Outer dark titanium chassis
    dev_draw.rounded_rectangle([0, 0, DEV_W, DEV_H], radius=DEV_RADIUS, fill=(24, 30, 40, 255))

    # Specular rim highlight (light from top-left)
    rim_layer = Image.new("RGBA", (DEV_W, DEV_H), (0, 0, 0, 0))
    rim_draw = ImageDraw.Draw(rim_layer)
    rim_draw.rounded_rectangle([0, 0, DEV_W, DEV_H], radius=DEV_RADIUS, outline=(255, 255, 255, 115), width=2)
    device_img = Image.alpha_composite(device_img, rim_layer)

    # Paste masked screen directly into chassis
    device_img.paste(screen_with_glare, (BEZEL, BEZEL), screen_mask)

    # Inner bezel border highlight around screen
    inner_rim = Image.new("RGBA", (DEV_W, DEV_H), (0, 0, 0, 0))
    inner_draw = ImageDraw.Draw(inner_rim)
    inner_draw.rounded_rectangle(
        [BEZEL - 1, BEZEL - 1, BEZEL + SCREEN_W, BEZEL + SCREEN_H],
        radius=SCREEN_RADIUS,
        outline=(10, 14, 20, 220),
        width=1
    )
    device_img = Image.alpha_composite(device_img, inner_rim)

    # 5. Prominent, Realistic Punch-hole Camera Module (diameter 36px)
    cam_cx = DEV_W // 2
    cam_cy = BEZEL + 28
    cam_r = 16

    cam_layer = Image.new("RGBA", (DEV_W, DEV_H), (0, 0, 0, 0))
    cam_draw = ImageDraw.Draw(cam_layer)

    # Metallic outer bezel ring
    cam_draw.ellipse([cam_cx-cam_r-2, cam_cy-cam_r-2, cam_cx+cam_r+2, cam_cy+cam_r+2], fill=(12, 16, 22, 255), outline=(55, 68, 85, 255), width=1)
    # Deep obsidian optical sensor core
    cam_draw.ellipse([cam_cx-cam_r, cam_cy-cam_r, cam_cx+cam_r, cam_cy+cam_r], fill=(6, 8, 12, 255))
    # Internal lens element ring
    cam_draw.ellipse([cam_cx-cam_r+4, cam_cy-cam_r+4, cam_cx+cam_r-4, cam_cy+cam_r-4], outline=(28, 48, 70, 220), width=1)
    # Anti-reflective cyan/sapphire coating reflection
    cam_draw.ellipse([cam_cx-7, cam_cy-8, cam_cx-3, cam_cy-4], fill=(0, 212, 255, 140))
    # Specular lens highlight pin
    cam_draw.ellipse([cam_cx-5, cam_cy-6, cam_cx-3, cam_cy-4], fill=(255, 255, 255, 240))

    device_img = Image.alpha_composite(device_img, cam_layer)

    # 6. Realistic Multi-Stage Drop Shadow
    SHADOW_PAD = 120
    shadow_w = DEV_W + SHADOW_PAD * 2
    shadow_h = DEV_H + SHADOW_PAD * 2
    shadow_img = Image.new("RGBA", (shadow_w, shadow_h), (0, 0, 0, 0))
    sh_draw = ImageDraw.Draw(shadow_img)

    # Stage 1: Ambient diffuse shadow
    sh_draw.rounded_rectangle(
        [SHADOW_PAD, SHADOW_PAD + 28, SHADOW_PAD + DEV_W, SHADOW_PAD + DEV_H + 28],
        radius=DEV_RADIUS,
        fill=(0, 0, 0, 120)
    )
    # Stage 2: Deep contact shadow
    sh_draw.rounded_rectangle(
        [SHADOW_PAD + 10, SHADOW_PAD + 14, SHADOW_PAD + DEV_W - 10, SHADOW_PAD + DEV_H + 14],
        radius=DEV_RADIUS,
        fill=(0, 0, 0, 160)
    )
    shadow_blurred = shadow_img.filter(ImageFilter.GaussianBlur(38))

    return device_img, shadow_blurred, SHADOW_PAD


def generate_screenshot(slide_cfg, locale_key, output_path):
    """Assembles the promotional image for a slide in the specified locale and saves as 24-bit RGB PNG."""
    loc = slide_cfg["locales"][locale_key]
    print(f"[{locale_key.upper()}] Generating: {loc['title']} -> {output_path}...")

    # 1. Atmospheric Aurora Background
    canvas = create_aurora_background(slide_cfg)

    # 2. Header (Tag, Title, Subtitle, and Decorative Divider Beam)
    canvas, divider_y = draw_header_texts(canvas, slide_cfg, locale_key)

    # 3. Smartphone Mockup
    device_img, shadow_img, shadow_pad = render_device_mockup(slide_cfg["source"])

    # Position device centered horizontally, placed harmoniously right below divider beam
    dev_w, dev_h = device_img.size
    dev_x = (WIDTH - dev_w) // 2
    # Generous, relaxed spacing below divider line
    dev_y = divider_y + 48

    # Paste shadow first
    canvas.paste(shadow_img, (dev_x - shadow_pad, dev_y - shadow_pad), shadow_img)

    # Paste device
    canvas.paste(device_img, (dev_x, dev_y), device_img)

    # Convert to 24-bit RGB (Google Play Store compliance: strictly no alpha channel)
    final_rgb = canvas.convert("RGB")

    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    final_rgb.save(output_path, format="PNG", optimize=True)
    print(f"[{locale_key.upper()}] Saved: {output_path} ({final_rgb.size[0]}x{final_rgb.size[1]} RGB)")


def main():
    base_dir = "play_store_screenshots"
    locales = [("ca", "Catalan"), ("es", "Español"), ("en", "English")]

    print("=" * 65)
    print("RadarCAT - Google Play Store Multi-Language Screenshot Generator")
    print(f"Target Resolution: {WIDTH}x{HEIGHT} (20:9 Aspect Ratio)")
    print(f"Languages: {', '.join([name for _, name in locales])}")
    print("=" * 65)

    for loc_code, loc_name in locales:
        loc_dir = os.path.join(base_dir, loc_code)
        os.makedirs(loc_dir, exist_ok=True)
        print(f"\n--- Processing {loc_name} ({loc_code.upper()}) ---")
        
        for idx, slide in enumerate(SLIDES):
            out_file = os.path.join(loc_dir, f"screenshot_{idx + 1}.png")
            generate_screenshot(slide, loc_code, out_file)
            
            # Keep default Catalan also in root for backward compatibility
            if loc_code == "ca":
                root_file = os.path.join(base_dir, f"screenshot_{idx + 1}.png")
                import shutil
                shutil.copyfile(out_file, root_file)

    print("\n" + "=" * 65)
    print(f"Successfully generated all screenshots for CA, ES, and EN in ./{base_dir}/")
    print("=" * 65)


if __name__ == "__main__":
    main()
