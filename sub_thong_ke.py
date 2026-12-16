"""Thống kê sĩ số (subscriber mới – câu hỏi 4).

Chỉ cần tạo hàng đợi mới gắn vào exchange 'dang-ky'; KHÔNG sửa publisher.
"""
import os

from common import base_parser, load_state, run_subscriber, save_state

STATE_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "thong_ke_state.json")


def main():
    args = base_parser("Subscriber Thống kê sĩ số", "q.thong-ke").parse_args()
    if args.reset and os.path.exists(STATE_FILE):
        os.remove(STATE_FILE)
    state = load_state(STATE_FILE, {"processed": [], "lop": {}})
    processed = set(state["processed"])

    def handle(ev):
        eid = ev["event_id"]
        if eid in processed:
            print(f"[Thống kê] Bỏ qua thông báo trùng {eid}")
            return
        sv_list = state["lop"].setdefault(ev["course_id"], [])
        if ev["student_id"] not in sv_list:
            sv_list.append(ev["student_id"])
        processed.add(eid)
        state["processed"] = sorted(processed)
        save_state(STATE_FILE, state)
        bang = ", ".join(f"{m}: {len(s)}" for m, s in sorted(state["lop"].items()))
        print(f"[Thống kê] Sĩ số -> {bang}")

    run_subscriber("Thống kê", args, handle)


if __name__ == "__main__":
    main()
