"""Phần dùng chung cho publisher và các subscriber (RabbitMQ + pika)."""
import argparse
import json
import os

import pika

AMQP_URL = os.getenv("AMQP_URL", "amqp://guest:guest@localhost:5672/%2F")

EXCHANGE = "dang-ky"          # exchange fanout: "kênh vào" của publisher
DLX = "dang-ky.dlx"           # exchange nhận message hỏng (dead-letter)
DLQ = "q.dead-letter"         # hàng đợi giữ message hỏng để xem sau

REQUIRED_FIELDS = ("event_id", "student_id", "course_id", "credits")


def connect():
    return pika.BlockingConnection(pika.URLParameters(AMQP_URL))


def setup_exchanges(ch):
    """Khai báo exchange chính + dead-letter. Gọi nhiều lần vẫn an toàn."""
    ch.exchange_declare(EXCHANGE, exchange_type="fanout", durable=True)
    ch.exchange_declare(DLX, exchange_type="fanout", durable=True)
    ch.queue_declare(DLQ, durable=True)
    ch.queue_bind(DLQ, DLX)


def parse_event(body):
    ev = json.loads(body)
    missing = [k for k in REQUIRED_FIELDS if k not in ev]
    if missing:
        raise ValueError(f"thiếu trường {missing}")
    ev["credits"] = int(ev["credits"])
    return ev


def load_state(path, default):
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    return default


def save_state(path, state):
    """Ghi file trạng thái an toàn (ghi file tạm rồi đổi tên)."""
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def base_parser(description, default_queue):
    p = argparse.ArgumentParser(description=description)
    p.add_argument("--queue", default=default_queue,
                   help=f"tên hàng đợi (mặc định: {default_queue} – hàng đợi riêng)")
    p.add_argument("--temp", action="store_true",
                   help="dùng hàng đợi tạm (exclusive, tự xóa khi tắt) – minh họa bị mất message")
    p.add_argument("--reset", action="store_true", help="xóa trạng thái đã lưu trước khi chạy")
    return p


def run_subscriber(name, args, handle):
    """Nối tới broker, tạo/gắn hàng đợi vào exchange, nhận message với ack thủ công."""
    conn = connect()
    ch = conn.channel()
    setup_exchanges(ch)

    if args.temp:
        # Hàng đợi tạm: broker tự đặt tên, xóa ngay khi chương trình tắt
        queue = ch.queue_declare("", exclusive=True).method.queue
    else:
        # Hàng đợi durable: vẫn còn (và vẫn nhận message) khi subscriber tắt
        queue = args.queue
        ch.queue_declare(queue, durable=True,
                         arguments={"x-dead-letter-exchange": DLX})
    ch.queue_bind(queue, EXCHANGE)
    ch.basic_qos(prefetch_count=1)

    def on_message(channel, method, props, body):
        try:
            ev = parse_event(body)
        except Exception as e:  # poison message -> dead-letter, không requeue
            print(f"[{name}] Message hỏng, chuyển sang {DLQ}: {body[:80]!r} ({e})")
            channel.basic_nack(method.delivery_tag, requeue=False)
            return
        if method.redelivered:
            print(f"[{name}] (message được giao lại: {ev['event_id']})")
        handle(ev)
        # Chỉ ack SAU KHI xử lý xong. Nếu chương trình chết giữa chừng,
        # RabbitMQ sẽ giao lại message này.
        channel.basic_ack(method.delivery_tag)

    ch.basic_consume(queue, on_message, auto_ack=False)
    print(f"[{name}] Đang nghe hàng đợi '{queue}' (exchange '{EXCHANGE}'). Ctrl+C để dừng.")
    try:
        ch.start_consuming()
    except KeyboardInterrupt:
        print(f"\n[{name}] Dừng.")
    finally:
        if conn.is_open:
            conn.close()
