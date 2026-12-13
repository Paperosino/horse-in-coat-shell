"""Submit the actual form in isolated Firefox to a localhost test receiver."""
import io, sys, subprocess, tempfile
from email.parser import BytesParser
from email.policy import default
from http.server import HTTPServer, BaseHTTPRequestHandler
from pathlib import Path
from PIL import Image
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"shell/assets"))
import ocr

class Receiver(BaseHTTPRequestHandler):
    def do_POST(self):
        self.server.body=self.rfile.read(int(self.headers["Content-Length"]))
        self.server.content_type=self.headers["Content-Type"]
        self.send_response(204)
        self.end_headers()

with tempfile.TemporaryDirectory() as tmp, HTTPServer(("127.0.0.1",0),Receiver) as receiver:
    path=Path(tmp)/"test.png"
    sample=Image.new("RGB",(320,160),"yellow")
    sample.paste("blue",(0,0,130,160))
    sample.save(path)
    form=ocr.lens_form(path).replace(b"https://lens.google.com/upload",f"http://127.0.0.1:{receiver.server_port}/upload".encode())
    assert b"google.com" not in form
    popen=subprocess.Popen
    procs=[]
    def launch(argv,**kwargs):
        procs.append(popen(["firefox","--headless","--no-remote","--profile",tmp,argv[1]],**kwargs))
        return procs[-1]
    try:
        with patch.object(ocr,"lens_form",return_value=form),patch.object(subprocess,"Popen",launch):
            assert ocr.lens_upload(path)==0 and not path.exists()
        receiver.timeout=10
        receiver.handle_request()
        msg=BytesParser(policy=default).parsebytes(b"Content-Type: "+receiver.content_type.encode()+b"\r\n\r\n"+receiver.body)
        parts={p.get_param("name",header="content-disposition"):p.get_payload(decode=True) for p in msg.iter_parts()}
        assert parts["processed_image_dimensions"]==b"320,160"
        picture=Image.open(io.BytesIO(parts["encoded_image"]))
        assert picture.getpixel((50,30))[2]>240 and picture.getpixel((250,30))[0]>240
        print("PASS: Firefox submitted JPEG pixels and dimensions to local receiver")
    finally:
        for proc in procs:
            proc.terminate()
            proc.wait(timeout=8)
