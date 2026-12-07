# Edit VDO with AI: From Zero to Your Own Style

คลาส **AI for Production Editor** — Claude Code + HyperFrames  
เว็บคู่มือทำตามทีละขั้น เริ่มจากศูนย์จนเก็บสไตล์ของตัวเองเป็น skill

Live: https://schwatkho.github.io/edit-vdo-with-ai/

เปิด `index.html` ในเบราว์เซอร์ได้เลย ไม่ต้องมีขั้นตอน build

## แบบตัวอักษร

ใช้ชุดฟอนต์ CI ของ popcont จาก popcont-video-kit:

- หัวข้อภาษาอังกฤษ: [Space Grotesk](https://fonts.google.com/specimen/Space+Grotesk) (SIL OFL) — ดู `fonts/OFL.txt`
- เนื้อหาภาษาอังกฤษ: [DM Sans](https://fonts.google.com/specimen/DM+Sans) (SIL OFL)
- ภาษาไทย: FC Iconic (Fontcraft, ลิขสิทธิ์ของ popcont)

## สี

โทนส้มตามแบรนด์ popcont / [popcont.ai](https://popcont.ai): หลัก `#FE5E15`, พื้นอุ่น `#f7f6f4`, น้ำเงิน `#1E51E5`, เหลือง `#F5A623`


## ติดตั้งเครื่องมือบน Mac อัตโนมัติ

สคริปต์ `setup.sh` เช็กแล้วติดตั้งเฉพาะตัวที่ยังไม่มีหรือเวอร์ชันต่ำเกินไป

```bash
curl -fsSL https://schwatkho.github.io/edit-vdo-with-ai/setup.sh | bash
```

## ทางที่ง่ายที่สุด: ให้ Claude Desktop ติดตั้งให้ (ไม่ใช้ sudo / ไม่ใช้ Homebrew)

`setup-nosudo.sh` ลง Node.js (จาก nodejs.org), FFmpeg และ FFprobe (ไบนารีสำเร็จรูป) ลงใน `~/.local` แล้วติดตั้ง skill ของ HyperFrames และรัน doctor นักเรียนเปิดแอป Claude Desktop (แผน Pro ขึ้นไป) เข้าโหมด Code เลือกโฟลเดอร์ แล้ววางพรอมต์ตั้งค่าตามหน้าบทเรียน
