from pathlib import Path
from PIL import Image,ImageChops
from reportlab.pdfgen.canvas import Canvas
from reportlab import rl_config
rl_config.useA85 = 0
from reportlab.lib.colors import HexColor
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.platypus import Paragraph
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
ROOT = Path(__file__).resolve().parents[1]
D = ROOT / "docs" / "assets" / "terminal"
DOCS = ROOT / "docs"
out=DOCS/'STDE202_DevOps_Report.pdf'
out.parent.mkdir(parents=True,exist_ok=True)
from docx import Document
from docx.shared import Inches, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.opc.constants import RELATIONSHIP_TYPE
import html
import re
import json
for n, win, linux in [('Main','calibri.ttf','lato/Lato-Regular.ttf'),('Bold','calibrib.ttf','lato/Lato-Bold.ttf'),('Title','cambria.ttc','dejavu/DejaVuSerif.ttf')]:
 p=Path('C:/Windows/Fonts')/win
 if not p.exists(): p=Path('/usr/share/fonts/truetype')/linux
 pdfmetrics.registerFont(TTFont(n,str(p)))
evidence=json.loads((D/'release.json').read_text())
count=evidence['count']
doc=Document()
section=doc.sections[0]
section.page_width=Inches(8.27);section.page_height=Inches(11.69)
section.left_margin=section.right_margin=Inches(.62)
section.top_margin=section.bottom_margin=Inches(.65)
normal=doc.styles['Normal']
normal.font.name='Calibri';normal.font.size=Pt(11)
normal.paragraph_format.space_after=Pt(7)
normal.paragraph_format.line_spacing=1.03
header=section.header.paragraphs[0]
header.text='VIJAYBHOOMI SCHOOL OF SCIENCE AND TECHNOLOGY     STDE202'
header.runs[0].font.size=Pt(9)
footer=section.footer.paragraphs[0]
footer.text='Rudra Patel  /  2024SEPVUGP0037'
footer.add_run('     |     ')
field=OxmlElement('w:fldSimple');field.set(qn('w:instr'),'PAGE');footer._p.append(field)
markdown=[]
def link_paragraph(text):
 p=doc.add_paragraph()
 match=re.fullmatch(r'<link href="([^"]+)"[^>]*><u>(.*?)</u></link>',text)
 if match:
  url,label=match.groups()
  hyperlink=OxmlElement('w:hyperlink');hyperlink.set(qn('r:id'),p.part.relate_to(url,RELATIONSHIP_TYPE.HYPERLINK,is_external=True))
  r=OxmlElement('w:r');props=OxmlElement('w:rPr');color=OxmlElement('w:color');color.set(qn('w:val'),'006F70');props.append(color);r.append(props)
  t=OxmlElement('w:t');t.text=label;r.append(t);hyperlink.append(r);p._p.append(hyperlink)
  markdown.append(f'[{label}]({url})')
 else:
  plain=html.unescape(re.sub(r'<[^>]+>','',text))
  p.add_run(plain);markdown.append(plain)
 return p

c=Canvas(str(out),pagesize=A4); w,h=A4;c.setTitle('DevOps 1 End-Term Project Report');c.setAuthor('Rudra Patel')
ink='#163044';accent='#006F70';muted='#4E6271';left=44; width=w-88
def txt(x,y,s,font='Main',size=12,color=ink):
 c.setFillColor(HexColor(color));c.setFont(font,size);c.drawString(x,h-y,s)
def para(s,size=12,color=ink,space=11,font='Main'):
 global y
 wp=link_paragraph(s)
 for run in wp.runs: run.font.size=Pt(size)
 p=Paragraph(s,ParagraphStyle('p',fontName=font,fontSize=size,leading=size*1.27,textColor=HexColor(color)));_,ht=p.wrap(width,800);p.drawOn(c,left,h-y-ht);y+=ht+space
def head(num,title,small):
 global y
 if num>1: doc.add_page_break()
 doc.add_heading(title,0 if num==1 else 1)
 markdown.append(('# ' if num==1 else '## ')+title)
 txt(left,38,'VIJAYBHOOMI SCHOOL OF SCIENCE AND TECHNOLOGY','Bold',9,accent)
 c.setFont('Main',9);c.setFillColor(HexColor(muted));c.drawRightString(w-left,h-38,'STDE202   /   DEVOPS 1')
 c.setStrokeColor(HexColor('#BECFD0'));c.line(left,h-49,w-left,h-49)
 txt(left,82,small,'Bold',11,accent);txt(left,120,title,'Title',28);y=140
def sub(s):
 global y
 doc.add_heading(s,2);markdown.append('### '+s)
 txt(left,y+15,s,'Bold',15);y+=23
def fig(k,caption):
 global y
 doc.add_picture(str(D/(k+'.png')),width=Inches(6.65))
 markdown.append(f'![{caption}](assets/terminal/{k}.png)')
 im=Image.open(D/(k+'.png')).convert('RGB'); iw,ih=im.size
 ht=width*ih/iw;c.drawImage(str(D/(k+'.png')),left,h-y-ht,width,ht);y+=ht+5;para(caption,10,muted,12)
def end(n):
 assert y<797,(n,y)
 c.setStrokeColor(HexColor('#BECFD0'));c.line(left,43,w-left,43)
 txt(left,h-26,'Rudra Patel   /   2024SEPVUGP0037','Main',9,muted);txt(w-left-26,h-26,f'{n} / 6','Bold',9,accent);c.showPage()
head(1,'DevOps 1 End-Term Project Report','DECEMBER 2026   /   FLASK DEPLOYMENT ON WSL2')
para('Rudra Patel   |   Registration no. 2024SEPVUGP0037',14,ink,18,'Bold')

sub('Architecture')
para('An inbound request to the WSL address follows the upper row. DNS supplies the address before the client opens its TCP connection.',11,ink,6)
def wire(x1,t1,x2,t2,color=accent):
 import math
 a=math.atan2(t2-t1,x2-x1); c.setStrokeColor(HexColor(color)); c.setLineWidth(0.85)
 c.line(x1,h-t1,x2,h-t2)
 for delta in (-.53,.53):
  c.line(x2,h-t2,x2-4*math.cos(a+delta),h-t2+4*math.sin(a+delta))
def card(x,top,wd,ht,edge,fill):
 c.setLineWidth(.8);c.setStrokeColor(HexColor(edge));c.setFillColor(HexColor(fill));c.roundRect(x,h-top-ht,wd,ht,4,stroke=1,fill=1)
def middle(x,t,label,font,sz):
 c.setFillColor(HexColor(ink));c.setFont(font,sz);c.drawCentredString(x,h-t,label)
top=y+4
nodes=[('Client','Browser / curl','GET /health'),('DNS','nip.io A record','172.25.156.42'),('TCP / IPv4','WSL eth0','port 80'),('UFW','Allow HTTP','default deny'),('Nginx','Reverse proxy','port 80'),('Loopback','127.0.0.1','port 8000'),('Gunicorn','Flask app','user: webapp')]
sizes=[61,79,61,63,62,61,width-61-79-61-63-62-61-48]
x=left;centers=[]
for n,((name,l1,l2),sz) in enumerate(zip(nodes,sizes)):
 edge,fill=('#AF7225','#FFF4E4') if n==3 else (('#15836A','#E8F6EF') if n==6 else ('#46709D','#EEF4FB'))
 card(x,top,sz,44,edge,fill);cx=x+sz/2;centers.append(cx)
 middle(cx,top+14,name,'Bold',10);middle(cx,top+27,l1,'Main',8);middle(cx,top+37,l2,'Main',8)
 if n<6:wire(x+sz,top+22,x+sz+7,top+22,'#46709D')
 x+=sz+8
row=top+68
card(left,row,240,54,'#849BA8','#F3F6F8');card(left+251,row,width-251,54,'#679888','#F0F7F3')
txt(left+9,row+14,'Runtime configuration','Bold',10,accent)
txt(left+9,row+29,'/etc/webapp/.env and app.conf configure the app.','Main',9)
txt(left+9,row+43,'monitor.conf holds the resource thresholds.','Main',9)
txt(left+260,row+14,'Scheduled health check','Bold',10,accent)
txt(left+260,row+29,'Cron runs webapp-monitor every five minutes.','Main',9)
txt(left+260,row+43,'Results go to /var/log/webapp/monitor.log.','Main',9)
wire(left+225,row,centers[6],top+45,'#849BA8');wire(centers[4],row,centers[4],top+45,'#15836A')
doc.add_picture(str(D/'request-path.png'),width=Inches(6.65))
markdown.append('![HTTP request path and runtime operations](assets/terminal/request-path.png)')
y=row+65
para('Nginx passes the client address in forwarding headers. Gunicorn serves Flask under systemd. The terminal checks below use loopback to test the proxy and backend separately.',11,ink,8)
fig('network','Figure 1. Windows Terminal on the lab host. DNS returned loopback for the test name, the local ping succeeded, and the proxied request returned HTTP 200.')
end(1)
head(2,'Server preparation and deployment','02   /   RUNTIME')
para('Ubuntu supplies Git, Python, OpenSSH and Nginx. The application runs from a Python virtual environment under /opt/webapp. systemd starts Gunicorn as the dedicated webapp user and restarts the service after a failure.')
fig('deploy','Figure 2. Installed package versions, systemd settings, ownership and listening sockets. Nginx accepts TCP port 80. Gunicorn listens only on 127.0.0.1:8000.')
sub('Configuration and write access')
para('The checkout separates app/, configs/, scripts/ and docs/. In the deployment, /etc/webapp/.env supplies environment variables, including the bind address and port. The Flask factory reads application settings from app.conf. Root owns the environment file, and mode 0640 allows the service group to read it. The webapp account owns /var/log/webapp so it can write logs.')
end(2)
head(3,'SSH and firewall policy','03   /   ACCESS CONTROL')
para('The administrator connects with an SSH key. Effective daemon settings disable root and password login. The final command opens a new SSH connection in batch mode and prints the remote account name.')
fig('access','Figure 3. UFW rules, effective sshd settings and a successful local SSH session as rudra.')
sub('Interpreting the network boundary')
para('UFW denies incoming traffic by default and explicitly allows SSH (22), HTTP (80) and HTTPS (443). The Nginx site serves HTTP on port 80. Allowing TCP port 443 in the firewall does not configure TLS.')
para('The final SSH command returned rudra. It exercised the lab administrator’s key against the SSH daemon inside WSL.')
end(3)
head(4,'Diagnosing a failed request','04   /   INCIDENT AND RECOVERY')
para('In the recorded 17 December exercise, stopping webapp.service left Nginx running. The proxy returned 502 and the monitor recorded the same failure. The request reached the proxy, narrowing the investigation to the upstream service.')
fig('fault','Figure 4. The first two commands display the archived outage. The service and curl commands show the current deployment.')
sub('Recovery and follow-up')
para('Starting webapp.service restored the upstream. An immediate probe still saw 502 while the workers started. A bounded retry then reached Flask. The fresh checks show both services active and the proxied health route returning 200.')
para('A request to /no-such-route returned 404 on the same host. Comparing it with /health distinguishes an unknown application path from an unavailable backend.')
end(4)
head(5,'Monitoring and repeatable setup','05   /   AUTOMATION')
para('Cron runs the monitor every five minutes as webapp. The script samples CPU counters in /proc/stat, estimates memory use from MemAvailable and reads root filesystem usage with df. It logs timestamps and threshold warnings in /var/log/webapp/monitor.log. A failed HTTP probe returns a nonzero exit status.')
fig('monitor','Figure 5. A fresh monitor run under the scheduled account, followed by archived entries from the two-run provisioning test.')
sub('Reproducing the deployment')
para('On a fresh Ubuntu guest, enroll the administrator SSH public key, then run sudo bash scripts/setup.sh from the project checkout. It installs dependencies, prepares accounts and directories, deploys the unit and proxy, applies access rules and installs the cron schedule. Run sudo bash scripts/verify.sh to check services, network access and endpoints.')
para('The 18 December transcript records two completed provisioning runs on an isolated guest. Markers in both logs survived the rerun.')
end(5)
head(6,'Repository and releases','06   /   VERSION CONTROL')
para(f'Immediately before the final evidence update, the captured revision contains {count} commits covering deployment, firewall rules, network verification, monitoring and reporting. Tag v1.0 identifies commit 2cea225. The later v1.1 tag identifies c53d1ef.')
fig('release',f'Figure 6. The local checkout shows {count} commits, both tagged revisions, the ignore checks and a clean working tree before this evidence is committed.')
para('The repository includes the setup instructions, scripts and configuration templates. Git ignores the live .env file, ordinary logs and private key patterns.',11,ink,5)
para('<link href="https://github.com/rsp45/stde202-devops-webapp" color="#006F70"><u>Project repository on GitHub</u></link>',11)
sub('Conclusion')
para('The final request through Nginx returned HTTP 200, and the monitor recorded a healthy response under the webapp account. The outage exercise explained the value of probing /health. Nginx continued to answer after Gunicorn stopped, but /health returned 502 until the workers were ready again.',11,ink,0)
end(6);c.save()
doc.save(DOCS/'STDE202_DevOps_Report.docx')
(DOCS/'report.md').write_text('\n\n'.join(markdown)+'\n',encoding='utf-8')
