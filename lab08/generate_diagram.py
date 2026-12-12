from PIL import Image, ImageDraw, ImageFont
from pathlib import Path

OUT = Path(__file__).with_name('erDiagram.png')
font_path = '/System/Library/Fonts/Supplemental/Arial.ttf'
bold_path = '/System/Library/Fonts/Supplemental/Arial Bold.ttf'
font = ImageFont.truetype(font_path, 26)
small = ImageFont.truetype(font_path, 23)
label = ImageFont.truetype(bold_path, 25)
title = ImageFont.truetype(bold_path, 42)
image = Image.new('RGB', (1680, 980), '#f8fafc')
d = ImageDraw.Draw(image)
d.text((65, 34), 'ER модель возвратов Olist', font=title, fill='#172554')
d.text((67, 88), 'Вариант 1   •   схема lab связана с исходными таблицами olist', font=font, fill='#475569')

def box(x, y, w, h, name, rows, kind):
    border = '#2563eb' if kind == 'lab' else '#64748b'
    head = '#dbeafe' if kind == 'lab' else '#e2e8f0'
    d.rounded_rectangle((x,y,x+w,y+h), radius=16, fill='white', outline=border, width=3)
    d.rounded_rectangle((x,y,x+w,y+57), radius=16, fill=head, outline=border, width=3)
    d.rectangle((x+2,y+40,x+w-2,y+57), fill=head)
    d.line((x,y+57,x+w,y+57), fill=border, width=3)
    d.text((x+20,y+11), name, font=label, fill='#0f172a')
    for i, row in enumerate(rows):
        d.text((x+20,y+76+i*36), row, font=small, fill='#334155')

def line(points, color='#334155'):
    d.line(points, fill=color, width=4, joint='curve')

def card(x,y,text):
    w=d.textlength(text,font=small)
    d.rounded_rectangle((x-8,y-5,x+w+8,y+30), radius=7, fill='#f8fafc')
    d.text((x,y),text,font=small,fill='#1e293b')

box(65,185,450,230,'olist.orders',[
    'PK  order_id', 'customer_id', 'order_status', 'delivered_customer_date'
],'olist')
box(65,595,450,230,'olist.order_items',[
    'PK  order_id + order_item_id', 'FK  order_id → orders', 'product_id', 'price'
],'olist')
box(645,175,450,290,'lab.returns',[
    'PK  return_id', 'FK  order_id → orders', 'FK  reason_code → reasons',
    'UQ  order_id + request_no', 'requested_at, status', 'UQ  return_id + order_id'
],'lab')
box(645,595,450,235,'lab.return_items',[
    'PK  return_id + order_item_id', 'FK  return_id + order_id → returns',
    'FK  order_id + order_item_id → items', 'refund_amount ≥ 0'
],'lab')
box(1215,185,400,200,'lab.return_reasons',[
    'PK  reason_code', 'UQ  reason_name', 'reason_name'
],'lab')

line([(515,275),(645,275)])
card(520,235,'1')
card(590,235,'0..N')
line([(1095,265),(1215,265)])
card(1103,225,'0..N')
card(1180,225,'1')
line([(870,465),(870,595)])
card(880,480,'1')
card(880,548,'0..N')
line([(515,700),(645,700)])
card(520,660,'1')
card(590,660,'0..N')
line([(210,415),(210,595)])
card(220,410,'1')
card(220,548,'0..N')

d.text((65,875),'PK — первичный ключ    FK — внешний ключ    UQ — уникальность', font=font, fill='#334155')
d.text((65,916),'Каждый возврат относится к доставленному заказу; это правило проверяет триггер.', font=font, fill='#334155')
image.save(OUT)
print(OUT)
