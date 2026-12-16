# Bài tập Publisher–Subscriber với RabbitMQ: Thông báo đăng ký môn

Môn **Kiến trúc phần mềm** – Bonus: Publisher–Subscriber.

Khi sinh viên đăng ký môn, chương trình **Đăng ký** chỉ đăng một sự kiện "SV đã đăng ký môn" lên RabbitMQ. Các chương trình **Email**, **Học phí**, **Thời khóa biểu** (và **Thống kê sĩ số**, thêm cho câu 4) tự nhận sự kiện qua hàng đợi riêng của mình. Bên gửi không biết bên nhận là ai.

```mermaid
flowchart LR
    P["publisher_dang_ky.py<br/>(Đăng ký)"] --> X{{"exchange dang-ky<br/>(fanout)"}}
    X --> Q1[q.email] --> S1[sub_email.py]
    X --> Q2[q.hoc-phi] --> S2[sub_hoc_phi.py]
    X --> Q3[q.tkb] --> S3[sub_tkb.py]
    X -.-> Q4[q.thong-ke] -.-> S4["sub_thong_ke.py (câu 4)"]
    Q1 & Q2 & Q3 & Q4 -. "message hỏng (nack)" .-> D{{dang-ky.dlx}} --> DQ[q.dead-letter]
```

| Mẫu Pub/Sub | Trong bài này (RabbitMQ) |
|---|---|
| Kênh vào của publisher | exchange `dang-ky`, kiểu **fanout**, durable |
| Kênh ra riêng cho từng subscriber | queue **durable** riêng: `q.email`, `q.hoc-phi`, `q.tkb`, `q.thong-ke` |
| Cơ chế chép message | **binding** từng queue vào exchange `dang-ky` |
| Báo đã xử lý xong | **ack thủ công** (`auto_ack=False`, chỉ `basic_ack` sau khi xử lý và lưu xong) |
| Message hỏng | `basic_nack(requeue=False)` → dead-letter `q.dead-letter` |

Mỗi thông báo (JSON, gửi ở chế độ **persistent**) gồm:

```json
{
  "event_id": "9b0c7c3e-...",   // mã riêng của thông báo (UUID)
  "student_id": "SV001",
  "course_id": "INT3105",
  "credits": 3,
  "occurred_at": "2026-12-15T15:30:00+00:00"
}
```

## Cấu trúc thư mục

| File | Vai trò |
|---|---|
| `publisher_dang_ky.py` | **Đăng ký**: gửi thông báo; `--resend` gửi lại thông báo cũ; `--list` xem đã gửi; `--bad` gửi message hỏng |
| `sub_email.py` | **Email**: in "Đã gửi email cho SV…" |
| `sub_hoc_phi.py` | **Học phí**: cộng `số tín chỉ × 500.000 đ`, in tổng tiền; idempotent theo `event_id` |
| `sub_tkb.py` | **Thời khóa biểu**: thêm môn, in danh sách môn |
| `sub_thong_ke.py` | **Thống kê sĩ số** từng môn (subscriber thêm cho câu 4) |
| `common.py` | Kết nối, khai báo exchange/queue, ack thủ công, dead-letter |
| `docker-compose.yml` | Chạy RabbitMQ `rabbitmq:4-management` |
| `demo/run_demo.cmd`, `demo/demo.ps1` | (Windows) Tự chạy toàn bộ kịch bản 5 câu hỏi và chụp ảnh vào `screenshots/` |
| `screenshots/` | Ảnh chụp màn hình làm bằng chứng (chạy thật trên máy) |

Các tùy chọn chung của mọi subscriber:

- `--queue TÊN`: đổi tên hàng đợi (dùng cho câu 2)
- `--temp`: dùng hàng đợi tạm (exclusive, tự xóa khi tắt), dùng cho câu 3 để thấy message bị mất
- `--reset`: xóa trạng thái đã lưu (`*_state.json`) trước khi chạy
- `sub_hoc_phi.py --no-idempotent`: tắt chống trùng (dùng cho câu 5)

## Cách chạy

Yêu cầu: Docker Desktop, Python 3.9+.

```powershell
# 1. Pull và chạy RabbitMQ
docker pull rabbitmq:4-management
docker compose up -d
# hoặc đúng lệnh trong slide:
# docker run -d --name rabbit -p 5672:5672 -p 15672:15672 rabbitmq:4-management
# Web UI: http://localhost:15672  (guest / guest)

# 2. Cài thư viện
python -m venv .venv
.venv\Scripts\activate            # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt

# (Windows) để in tiếng Việt không lỗi font trong terminal:
$env:PYTHONIOENCODING = "utf-8"
```

Mở **4 cửa sổ terminal**, mỗi cửa sổ chạy một subscriber:

```powershell
python sub_email.py
python sub_hoc_phi.py
python sub_tkb.py
python sub_thong_ke.py      # chỉ cần khi làm câu 4
```

Cửa sổ thứ 5 dùng để gửi thông báo:

```powershell
python publisher_dang_ky.py SV001 INT3105 3
python publisher_dang_ky.py --list
python publisher_dang_ky.py --resend <event_id>
```

> Lưu ý: exchange fanout chỉ chép message vào các queue **đã được bind** lúc gửi. Vì vậy hãy chạy mỗi subscriber **ít nhất một lần** (để tạo queue durable) trước khi gửi.

**Chạy lại toàn bộ kịch bản tự động (Windows):** nhấp đúp `demo\run_demo.cmd`. Script sẽ pull/chạy RabbitMQ, tạo `.venv`, cài pika, rồi mở các cửa sổ publisher/subscriber xếp cạnh nhau, chạy lần lượt câu 1 → 5 và lưu ảnh vào `screenshots\`. Ảnh trong repo được tạo theo cách này.

---

## Trả lời câu hỏi

### Câu 1. Đăng ký 1 môn: Email, Học phí, Thời khóa biểu có đều nhận được thông báo không?

**Thực hiện:** chạy 3 subscriber, rồi gửi:

```powershell
python publisher_dang_ky.py SV001 INT3105 3
```

**Kết quả:** **Có, cả 3 đều nhận được.** Đăng ký chỉ gửi **một** message vào exchange `dang-ky`. Đây là exchange kiểu **fanout**, nên RabbitMQ chép message đó vào **mọi queue đang được bind**: `q.email`, `q.hoc-phi`, `q.tkb`. Mỗi chương trình đọc queue riêng của mình nên đều nhận được một bản:

```
[Email]   Đã gửi email cho SV SV001: xác nhận đăng ký môn INT3105 (3 TC)
[Học phí] SV001 + INT3105: 3 TC × 500,000 = 1,500,000 đ -> TỔNG 1,500,000 đ
[TKB]     Thêm INT3105 cho SV001. Danh sách môn: INT3105
```

Lệnh `rabbitmqctl list_exchanges` / `list_bindings` cho thấy `dang-ky` là exchange kiểu `fanout`, đang bind với 3 queue `q.email`, `q.hoc-phi`, `q.tkb` (cũng xem được trên Web UI, tab *Exchanges → dang-ky → Bindings*).

![Câu 1 – ba subscriber đều nhận](screenshots/cau1.png)
![Câu 1 – binding của exchange dang-ky](screenshots/cau1-bindings.png)

### Câu 2. Nếu cả 3 chương trình cùng đọc một hàng đợi thì chuyện gì xảy ra? Vì sao?

**Thực hiện:** dừng 3 subscriber, chạy lại cả 3 trên **cùng một** queue `q.chung`, rồi đăng ký 3 môn:

```powershell
python sub_email.py   --queue q.chung
python sub_hoc_phi.py --queue q.chung --reset
python sub_tkb.py     --queue q.chung --reset

python publisher_dang_ky.py SV002 INT1001 3
python publisher_dang_ky.py SV002 INT1002 2
python publisher_dang_ky.py SV002 INT1003 4
```

**Kết quả (ảnh bên dưới):** mỗi thông báo **chỉ được một chương trình xử lý**. RabbitMQ chia lần lượt (round-robin):

| Thông báo | Chương trình nhận |
|---|---|
| SV002 – INT1001 (3 TC) | chỉ **Email** |
| SV002 – INT1002 (2 TC) | chỉ **Học phí** (tổng chỉ 1,000,000 đ thay vì 4,500,000 đ) |
| SV002 – INT1003 (4 TC) | chỉ **TKB** |

Hậu quả: SV chỉ nhận 1/3 email, học phí tính thiếu, TKB thiếu môn.

**Vì sao:** fanout chép message **theo queue**, không theo consumer. Exchange chỉ thấy **một** queue `q.chung`, nên chỉ có một bản message. Các consumer cùng đọc một queue là mẫu **Competing Consumers**: một message trong queue chỉ được giao cho **một** consumer (sau khi consumer đó ack thì message bị xóa khỏi queue). Muốn mọi bên đều nhận thì mỗi subscriber phải có **hàng đợi riêng** bind vào exchange. Đó chính là ý của Pub/Sub. Cùng đọc một queue chỉ hợp khi đó là **nhiều bản của cùng một chương trình** cần chia tải.

![Câu 2 – ba chương trình chia nhau message](screenshots/cau2.png)

### Câu 3. Tắt Học phí, đăng ký 5 môn rồi bật lại: Học phí có nhận đủ 5 không? Nếu mất thì sửa thế nào?

**Cách làm sai (hàng đợi tạm) → bị mất cả 5:**

```powershell
python sub_hoc_phi.py --temp --reset     # rồi Ctrl+C để tắt
1..5 | ForEach-Object { python publisher_dang_ky.py SV003 "MON0$_" 3 }
python sub_hoc_phi.py --temp             # bật lại: không nhận được gì
```

**Kết quả (ảnh `cau3-mat.png`):** sau khi bật lại, Học phí chỉ in dòng "Đang nghe hàng đợi 'amq.gen-…'" và **không nhận được thông báo nào**; `list_queues` lúc đó cũng không có queue nào của Học phí.

Queue tạm (exclusive, auto-delete) bị **xóa ngay khi Học phí tắt**. Lúc gửi 5 thông báo, không còn queue nào của Học phí được bind vào exchange, nên fanout không chép cho nó. Khi bật lại, queue mới được tạo nhưng 5 message đã qua rồi. Đây cũng là cách Redis Pub/Sub hoạt động: *offline là mất*.

**Cách sửa (cách chương trình dùng mặc định) → nhận đủ 5:**

```powershell
python sub_hoc_phi.py --reset            # chạy 1 lần để tạo q.hoc-phi, rồi Ctrl+C
1..5 | ForEach-Object { python publisher_dang_ky.py SV004 "MON0$_" 3 }
# rabbitmqctl list_queues: q.hoc-phi  messages_ready=5  consumers=0
python sub_hoc_phi.py                    # bật lại: nhận đủ 5, TỔNG = 7,500,000 đ
```

**Kết quả (ảnh `cau3-queue-ready.png`, `cau3-du-5.png`):** khi Học phí tắt, `q.hoc-phi` giữ **5 message chờ, 0 consumer**. Bật lại thì Học phí xử lý đủ MON01 → MON05, tổng **7,500,000 đ**, và queue về 0 message, 1 consumer.

Có 3 điều cần làm (đúng 3 khái niệm trong slide gợi ý):

1. **Queue durable, có tên cố định** (`q.hoc-phi`): queue vẫn tồn tại và vẫn được bind khi Học phí tắt, nên message vẫn được chép vào và nằm chờ. Queue durable cũng còn nguyên khi RabbitMQ khởi động lại.
2. **Message persistent** (`delivery_mode=2`): message được ghi xuống đĩa, không mất khi broker restart.
3. **Ack thủ công**: chỉ `basic_ack` **sau khi** cộng tiền và lưu xong. Nếu Học phí bị tắt giữa chừng, message chưa ack được RabbitMQ giao lại, không bị mất.

Thêm vào đó, publisher bật **publisher confirms** (`confirm_delivery`) để chắc broker đã nhận message.

![Câu 3 – queue tạm: mất message](screenshots/cau3-mat.png)
![Câu 3 – q.hoc-phi giữ 5 message khi Học phí tắt](screenshots/cau3-queue-ready.png)
![Câu 3 – bật lại nhận đủ 5](screenshots/cau3-du-5.png)

### Câu 4. Muốn thêm chương trình Thống kê sĩ số từng môn, có phải sửa chương trình Đăng ký không?

**Không.** Chỉ cần viết chương trình mới `sub_thong_ke.py`. Chương trình này tạo queue `q.thong-ke` và bind vào exchange `dang-ky`. `publisher_dang_ky.py` không đổi một dòng nào, vì publisher chỉ biết địa chỉ broker và tên exchange, không biết có bao nhiêu subscriber.

```powershell
python sub_thong_ke.py
python publisher_dang_ky.py SV005 INT3105 3
python publisher_dang_ky.py SV006 INT3105 3
python publisher_dang_ky.py SV006 INT2208 3
# [Thống kê] Sĩ số -> INT2208: 1, INT3105: 2
```

**Kết quả (ảnh `cau4.png`):** cả 4 chương trình đều nhận 3 thông báo; `list_bindings` cho thấy exchange `dang-ky` giờ bind với 4 queue (thêm `q.thong-ke`), trong khi publisher vẫn là file cũ.

Lưu ý: Thống kê chỉ nhận các thông báo gửi **sau khi** `q.thong-ke` được bind. Các đăng ký cũ hơn phải lấy từ CSDL hoặc gửi lại.

![Câu 4 – thêm Thống kê không sửa Đăng ký](screenshots/cau4.png)

### Câu 5. Một thông báo bị gửi 2 lần: học phí có bị cộng 2 lần không? Sửa thế nào?

**Nếu Học phí không chống trùng → có, bị cộng 2 lần:**

```powershell
python sub_hoc_phi.py --reset --no-idempotent
python publisher_dang_ky.py SV007 INT2208 3          # TỔNG 1,500,000 đ
python publisher_dang_ky.py --list                   # lấy event_id
python publisher_dang_ky.py --resend <event_id>      # TỔNG 3,000,000 đ  ← sai
```

RabbitMQ giao **"ít nhất một lần"** (at-least-once): message có thể đến 2 lần, ví dụ khi publisher gửi lại, hoặc subscriber xử lý xong nhưng chết trước khi ack nên broker giao lại (`redelivered`). Broker không biết hai message này là cùng một sự kiện.

**Sửa: làm Học phí idempotent theo `event_id`** (cách chương trình dùng mặc định):

```powershell
python sub_hoc_phi.py --reset
python publisher_dang_ky.py SV008 INT2208 3          # TỔNG 1,500,000 đ
python publisher_dang_ky.py --resend <event_id>
# [Học phí] Bỏ qua thông báo trùng <event_id> – tổng của SV008 vẫn là 1,500,000 đ
```

- Mỗi thông báo có **mã riêng** `event_id`. Gửi lại thì giữ nguyên mã.
- Học phí lưu tập `event_id` đã xử lý **cùng lúc** với tổng tiền (`hoc_phi_state.json`; trong hệ thống thật là một bảng có khóa unique, ghi cùng một transaction với việc cộng tiền), rồi mới ack.
- Gặp `event_id` đã có thì bỏ qua và vẫn ack. Xử lý trùng bao nhiêu lần cũng ra cùng một kết quả.

TKB và Thống kê cũng chống trùng như vậy. Email chống trùng trong bộ nhớ.

![Câu 5 – không idempotent: cộng 2 lần](screenshots/cau5-cong-2-lan.png)
![Câu 5 – idempotent: bỏ qua bản trùng](screenshots/cau5-idempotent.png)

---

## Thêm: message hỏng (dead-letter)

```powershell
python publisher_dang_ky.py --bad
```

Subscriber không đọc được message nên `nack(requeue=False)`. RabbitMQ chuyển message sang exchange `dang-ky.dlx` → queue `q.dead-letter` để xem sau, không làm subscriber kẹt vòng lặp (poison message).

![Thêm – message hỏng vào q.dead-letter](screenshots/them-dead-letter.png)

> Nếu trước đó đã tạo queue cùng tên mà không có tham số dead-letter, RabbitMQ sẽ báo lỗi `PRECONDITION_FAILED`. Hãy xóa queue đó trên Web UI (hoặc `docker compose down -v`) rồi chạy lại.

## Dọn dẹp

```powershell
docker compose down        # dừng RabbitMQ
docker compose down -v     # dừng và xóa luôn dữ liệu queue
```
