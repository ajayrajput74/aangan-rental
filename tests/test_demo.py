"""Local UI smoke test; requires Python Playwright and Chromium."""
from pathlib import Path
from threading import Thread
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from functools import partial
from playwright.sync_api import sync_playwright
import tempfile, datetime, os, base64, re
root=Path(__file__).resolve().parents[1]/'app/src/main/assets'
server=ThreadingHTTPServer(('127.0.0.1',0),partial(SimpleHTTPRequestHandler,directory=str(root)))
Thread(target=server.serve_forever,daemon=True).start()
with sync_playwright() as p:
    browser=p.chromium.launch(executable_path=os.environ.get('CHROMIUM','/usr/bin/chromium'),args=['--no-sandbox'])
    page=browser.new_page(viewport={'width':390,'height':844},device_scale_factor=1)
    errors=[];page.on('pageerror',lambda error:errors.append(str(error)))
    memory=os.environ.get('AANGAN_IN_MEMORY')=='1'
    if memory:
        # Execute bundled UI directly on blank document, no network or local URL navigation.
        html=(root/'index.html').read_text()
        html=re.sub(r'<meta http-equiv="Content-Security-Policy"[^>]*>','',html)
        html=html.replace('<link rel="stylesheet" href="style.css">','<style>'+ (root/'style.css').read_text()+'</style>')
        html=html.replace('<script src="config.js"></script>','<script>window.__testStorage=window.__testStorage||{}; Object.defineProperty(window,"localStorage",{configurable:true,value:{getItem:k=>window.__testStorage[k]??null,setItem:(k,v)=>window.__testStorage[k]=v,removeItem:k=>delete window.__testStorage[k]}});</script><script>'+ (root/'config.js').read_text()+'</script>')
        for filename in ['api.js','app.js']:
            script=(root/filename).read_text()
            if filename=='app.js':
                # Replace image URLs at the final DOM write using a test-only image handler.
                images={name:'data:image/svg+xml;base64,'+base64.b64encode((root/name).read_bytes()).decode() for name in ['room.svg','flat.svg','shop.svg']}
                import json
                script+='; new MutationObserver(()=>document.querySelectorAll("img").forEach(i=>{let v='+json.dumps(images)+'[i.getAttribute("src")];if(v)i.src=v})).observe(document.body,{childList:true,subtree:true}); document.querySelectorAll("img").forEach(i=>{let v='+json.dumps(images)+'[i.getAttribute("src")];if(v)i.src=v});'
            html=html.replace(f'<script src="{filename}"></script>','<script>'+script+'</script>')
        page.set_content(html)
    else:
        page.goto(f'http://127.0.0.1:{server.server_port}/index.html')
    page.get_by_text('Fully furnished private room',exact=True).wait_for()
    page.get_by_text('Modern 1 BHK apartment',exact=True).count()==0 or (_ for _ in ()).throw(AssertionError('Unapproved property visible'))
    shots=Path(os.environ.get('AANGAN_SCREENSHOTS',tempfile.gettempdir()));shots.mkdir(exist_ok=True)
    page.screenshot(path=str(shots/'aangan_customer.png'),full_page=True)
    page.get_by_text('Fully furnished private room',exact=True).click()
    page.get_by_role('button',name='Schedule free visit').click()
    page.locator('[name=date]').fill((datetime.date.today()+datetime.timedelta(days=1)).isoformat())
    page.locator('[name=time]').fill('12:00');page.locator('#visitform input[type=checkbox]').check();page.get_by_role('button',name='Send visit request').click()
    page.get_by_text('Visit requested',exact=True).first.wait_for()
    page.get_by_role('button',name='My spaces').click();page.screenshot(path=str(shots/'aangan_owner.png'),full_page=True)
    page.locator('[name=note]').fill('Meet at the reception');page.get_by_role('button',name='Accept visit').click()
    page.get_by_role('button',name='Confirm successful rental').click()
    page.get_by_role('button',name='Explore').click();page.get_by_role('button',name='Visits',exact=True).click()
    page.get_by_role('button',name='Confirm successful rental').click();page.get_by_text('Rental confirmed',exact=True).wait_for()
    page.get_by_role('button',name='Explore').click();assert page.get_by_text('Fully furnished private room',exact=True).count()==0
    page.get_by_role('button',name='Admin').click();page.screenshot(path=str(shots/'aangan_admin.png'),full_page=True)
    page.get_by_role('button',name='Listings',exact=True).click();page.get_by_role('button',name='Approve & publish').click()
    page.get_by_role('button',name='Explore').click();page.get_by_text('Modern 1 BHK apartment',exact=True).wait_for()
    page.get_by_role('button',name='My spaces').click();page.get_by_role('button',name='+ Add property').click()
    page.locator('[name=title]').fill('Test vacant room');page.locator('[name=locality]').fill('Rau');page.locator('[name=rent]').fill('5000');page.locator('[name=description]').fill('Test property description');page.locator('#addform input[type=checkbox]').check();page.get_by_role('button',name='Submit for review').click();page.get_by_text('Test vacant room',exact=True).wait_for()
    page.get_by_role('button',name='Explore').click();assert page.get_by_text('Test vacant room',exact=True).count()==0
    if not memory: page.reload();page.get_by_text('Modern 1 BHK apartment',exact=True).wait_for()
    else: assert page.evaluate("JSON.parse(localStorage.getItem('aangan.demo.v1')).properties.some(p=>p.id==='flat01' && p.status==='approved')")
    assert not errors,errors
    print('PASS: listing moderation, new owner listing, visits, dual confirmation, vacancy removal, persistence, no JS page errors')
    browser.close()
server.shutdown()
