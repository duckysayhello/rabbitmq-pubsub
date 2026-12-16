"""Đăng ký (publisher): gửi thông báo "SV đã đăng ký môn" lên exchange fanout.

Ví dụ:
  python publisher_dang_ky.py SV001 INT3105 3      # đăng ký 1 môn
  python publisher_dang_ky.py --list               # xem các thông báo đã gửi
  python publisher_dang_ky.py --resend <event_id>  # gửi lại thông báo cũ (cùng mã)
  python publisher_dang_ky.py --bad                # gửi 1 message hỏng (thử dead-letter)
"""
import argparse
import json
import os
import sys
import uuid
from datetime import datetime, timezone

import pika

from common import EXCHANGE, connect, setup_exchanges

LOG_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "sent_events.jsonl")


def publish(body: bytes, event_id: str):
    conn = connect()
    ch = conn.channel()
    setup_exchanges(ch)
    ch.confirm_delivery()  # broker xác nhận đã nhận message
    ch.basic_publish(
        exchange=EXCHANGE,
        routing_key="",  # fanout bỏ qua routing key
        body=body,
        properties=pika.BasicProperties(
            content_type="application/json",
            delivery_mode=pika.DeliveryMode.Persistent,  # message persistent
            message_id=event_id,
        ),
    )
    conn.close()


def read_log():
    if not os.path.exists(LOG_FILE):
        return []
    with open(LOG_FILE, encoding="utf-8") as f:
        return [json.loads(line) for line in f if line.strip()]


def main():
    p = argparse.ArgumentParser(description="Gửi thông báo đăng ký môn")
    p.add_argument("student_id", nargs="?")
    p.add_argument("course_id", nargs="?")
    p.add_argument("credits", nargs="?", type=int)
    p.add_argument("--resend", metavar="EVENT_ID", help="gửi lại thông báo cũ theo mã")
    p.add_argument("--list", action="store_true", help="liệt kê thông báo đã gửi")
    p.add_argument("--bad", action="store_true", help="gửi một message hỏng")
    a = p.parse_args()

    if a.list:
        for ev in read_log():
            print(f"{ev['event_id']}  {ev['student_id']}  {ev['course_id']}  {ev['credits']} TC")
        return

    if a.bad:
        publish(b'{"day la": "message hong"', "bad-" + uuid.uuid4().hex[:8])
        print("[Đăng ký] Đã gửi 1 message hỏng.")
        return

    if a.resend:
        ev = next((e for e in read_log() if e["event_id"] == a.resend), None)
        if ev is None:
            sys.exit(f"Không tìm thấy thông báo {a.resend}. Dùng --list để xem.")
        publish(json.dumps(ev, ensure_ascii=False).encode(), ev["event_id"])
        print(f"[Đăng ký] Đã GỬI LẠI thông báo {ev['event_id']} "
              f"({ev['student_id']} - {ev['course_id']} - {ev['credits']} TC)")
        return

    if not (a.student_id and a.course_id and a.credits):
        p.error("cần: student_id course_id credits (hoặc --list / --resend / --bad)")

    ev = {
        "event_id": str(uuid.uuid4()),          # mã riêng của thông báo
        "student_id": a.student_id,
        "course_id": a.course_id,
        "credits": a.credits,
        "occurred_at": datetime.now(timezone.utc).isoformat(),
    }
    publish(json.dumps(ev, ensure_ascii=False).encode(), ev["event_id"])
    with open(LOG_FILE, "a", encoding="utf-8") as f:
        f.write(json.dumps(ev, ensure_ascii=False) + "\n")
    print(f"[Đăng ký] Đã gửi thông báo {ev['event_id']}: "
          f"{ev['student_id']} đăng ký {ev['course_id']} ({ev['credits']} TC)")


if __name__ == "__main__":
    main()
