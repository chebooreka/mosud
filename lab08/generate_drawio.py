from pathlib import Path
from xml.etree import ElementTree as ET

out = Path(__file__).with_name('erDiagram.drawio')
mx = ET.Element('mxfile', {
    'host': 'app.diagrams.net', 'agent': 'Codex', 'version': '24.7.17', 'type': 'device'
})
diagram = ET.SubElement(mx, 'diagram', {'id': 'olist-returns-er', 'name': 'ER модель возвратов'})
model = ET.SubElement(diagram, 'mxGraphModel', {
    'dx': '1600', 'dy': '1000', 'grid': '1', 'gridSize': '10', 'guides': '1',
    'tooltips': '1', 'connect': '1', 'arrows': '1', 'fold': '1', 'page': '1',
    'pageScale': '1', 'pageWidth': '1640', 'pageHeight': '1020', 'math': '0', 'shadow': '0'
})
root = ET.SubElement(model, 'root')
ET.SubElement(root, 'mxCell', {'id': '0'})
ET.SubElement(root, 'mxCell', {'id': '1', 'parent': '0'})

def vertex(id, x, y, w, h, title, rows, lab=False):
    border = '#2563eb' if lab else '#64748b'
    header = '#dbeafe' if lab else '#e2e8f0'
    body = ''.join(f'<div style="margin:7px 0">{row}</div>' for row in rows)
    value = (f'<div style="font-family:Arial;font-size:18px;color:#0f172a">'
             f'<div style="background:{header};padding:10px 12px;margin:-10px -12px 12px -12px">'
             f'<b>{title}</b></div>{body}</div>')
    cell = ET.SubElement(root, 'mxCell', {
        'id': id, 'value': value,
        'style': f'rounded=1;whiteSpace=wrap;html=1;fillColor=#ffffff;strokeColor={border};'
                 'strokeWidth=2;align=left;verticalAlign=top;spacing=10;overflow=fill;',
        'vertex': '1', 'parent': '1'
    })
    ET.SubElement(cell, 'mxGeometry', {
        'x': str(x), 'y': str(y), 'width': str(w), 'height': str(h), 'as': 'geometry'
    })

def edge(id, source, target, label, exit_x, exit_y, entry_x, entry_y):
    cell = ET.SubElement(root, 'mxCell', {
        'id': id, 'value': label,
        'style': 'edgeStyle=orthogonalEdgeStyle;rounded=0;orthogonalLoop=1;jettySize=auto;'
                 'html=1;strokeColor=#334155;strokeWidth=2;startArrow=none;endArrow=none;'
                 f'exitX={exit_x};exitY={exit_y};entryX={entry_x};entryY={entry_y};'
                 'fontSize=16;fontColor=#172554;labelBackgroundColor=#f8fafc;',
        'edge': '1', 'parent': '1', 'source': source, 'target': target
    })
    ET.SubElement(cell, 'mxGeometry', {'relative': '1', 'as': 'geometry'})

vertex('orders', 70, 160, 425, 235, 'olist.orders', [
    'PK  order_id', 'customer_id', 'order_status', 'order_delivered_customer_date'
])
vertex('items', 70, 590, 425, 230, 'olist.order_items', [
    'PK  order_id + order_item_id', 'FK  order_id → orders', 'product_id', 'price'
])
vertex('returns', 625, 160, 460, 315, 'lab.returns', [
    'PK  return_id', 'FK  order_id → orders', 'FK  reason_code → return_reasons',
    'UQ  order_id + request_no', 'UQ  return_id + order_id', 'requested_at, status'
], True)
vertex('return_items', 625, 590, 460, 260, 'lab.return_items', [
    'PK  return_id + order_item_id', 'FK  return_id + order_id → returns',
    'FK  order_id + order_item_id → order_items', 'refund_amount ≥ 0'
], True)
vertex('reasons', 1215, 160, 370, 190, 'lab.return_reasons', [
    'PK  reason_code', 'UQ  reason_name', 'reason_name'
], True)

edge('e_orders_returns', 'orders', 'returns', '1 : 0..N', 1, .48, 0, .35)
edge('e_orders_items', 'orders', 'items', '1 : 0..N', .48, 1, .48, 0)
edge('e_reasons_returns', 'reasons', 'returns', '1 : 0..N', 0, .50, 1, .35)
edge('e_returns_return_items', 'returns', 'return_items', '1 : 0..N', .50, 1, .50, 0)
edge('e_items_return_items', 'items', 'return_items', '1 : 0..N', 1, .48, 0, .48)

note = ET.SubElement(root, 'mxCell', {
    'id': 'note',
    'value': 'PK — первичный ключ     FK — внешний ключ     UQ — уникальность<br>'
             'Участие каждого возврата в связи с заказом и причиной обязательно. '
             'Триггер допускает возврат только после доставки.',
    'style': 'rounded=1;whiteSpace=wrap;html=1;fillColor=#f1f5f9;strokeColor=#cbd5e1;'
             'fontSize=18;fontColor=#334155;align=left;verticalAlign=middle;spacing=14;',
    'vertex': '1', 'parent': '1'
})
ET.SubElement(note, 'mxGeometry', {
    'x': '70', 'y': '895', 'width': '1515', 'height': '80', 'as': 'geometry'
})

ET.indent(mx, space='  ')
ET.ElementTree(mx).write(out, encoding='utf-8', xml_declaration=True)
print(out)
