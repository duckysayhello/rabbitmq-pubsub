"""Email (subscriber): in "Đã gửi email cho SV ..."."""
from common import base_parser, run_subscriber

seen = set()  # chống gửi trùng email trong một lần chạy


def handle(ev):
    if ev["event_id"] in seen:
        print(f"[Email] Bỏ qua thông báo trùng {ev['event_id']}")
        return
    seen.add(ev["event_id"])
    print(f"[Email] Đã gửi email cho SV {ev['student_id']}: "
          f"xác nhận đăng ký môn {ev['course_id']} ({ev['credits']} TC)")


if __name__ == "__main__":
    args = base_parser("Subscriber Email", "q.email").parse_args()
    run_subscriber("Email", args, handle)
