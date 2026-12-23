# RV32I Multi-Cycle CPU + APB Bus + UVM Verification

RISC-V RV32I 명령어를 실행하는 Multi-Cycle CPU를 SystemVerilog로 설계하고, AMBA APB 버스로 메모리와 연결한 뒤 UVM으로 검증한 4인 팀 프로젝트입니다. 이 중 저는 **CPU와 메모리를 잇는 APB Bus 연동**을 맡았습니다.

| 담당 | 내용 |
| --- | --- |
| **이도성** | **APB Bus 연동: 메모리 주소 배치, CPU와 APB Requester 연결, 발표 자료의 APB 파트 작성** |
| 김도현, 김종윤, 김민 | Multi-Cycle CPU 설계, UVM 검증 환경 구축, 누적합 프로그램 검증 |

> 📑 발표 자료: [Project_RV32I_MC.pdf](docs/Project_RV32I_MC.pdf)

## 전체 구조

[![APB Integration](docs/apb_integration.png)](docs/apb_integration.png)

1. **CPU** — Instruction ROM에서 명령어를 읽어 FETCH → DECODE → EXECUTE → MEM → WB 순서로 실행합니다. 명령어마다 필요한 단계만 거칩니다.
2. **APB Requester (담당)** — Load/Store 명령어의 메모리 요청을 APB 전송으로 바꿉니다.
3. **APB Completer (메모리)** — 데이터를 저장하거나 읽어 돌려줍니다.

## 담당 파트: APB Bus 연동

수업에서 배운 APB 구조를 바탕으로, 팀에서 설계한 Multi-Cycle CPU에 맞게 응용했습니다.

```
CPU ── transfer, 주소, 데이터 ──▶ APB Requester ── PSEL, PENABLE ──▶ 메모리
    ◀────── ready, 읽은 값 ──────               ◀── PREADY, PRDATA ──
```

### ① 메모리 주소 배치

주소 상위 4비트만 보고 접근할 장치를 고르도록 영역을 나눴습니다.

| 주소 | 장치 | 상태 |
| --- | --- | --- |
| `0x1000_0000 ~ 0x1000_FFFF` | 메모리 (`PSEL0`) | 구현. 영역은 64 KB, 실제 메모리는 512바이트(32비트 × 128) |
| `0x2000_0000 ~` | GPI, GPO, GPIO, FND, UART 등 (`PSEL1~6`) | 확장용으로 비워 둔 영역 |

### ② CPU와 APB Requester 연결

CPU는 MEM 상태에서 `transfer`로 전송을 요청하고, `ready`가 올 때까지 그 상태에서 기다립니다. Requester는 세 상태로 전송을 처리합니다.

[![APB FSM](docs/apb_fsm.png)](docs/apb_fsm.png)

| 상태 | 동작 |
| --- | --- |
| IDLE | `transfer`가 들어오면 주소, 데이터, 쓰기 여부를 레지스터에 저장 |
| SETUP | 주소로 장치를 골라 `PSEL` 출력 |
| ACCESS | `PENABLE` 출력, `PREADY`가 오면 CPU에 `ready`를 전달하고 IDLE로 복귀 |

CPU의 `bus_addr`는 요청한 다음 클럭에 다른 값으로 바뀔 수 있습니다(아래 파형에서 `1000_0000` → `2234_5678`). Requester가 IDLE에서 저장한 값을 내보내므로, 전송이 끝날 때까지 `PADDR`와 `PWDATA`가 유지됩니다.

### ③ 쓰기 / 읽기 결과

`0x1000_0000`에 `0x1234_5678`을 쓰고 다시 읽어, 같은 값이 레지스터까지 돌아오는 것을 파형으로 확인할 수 있습니다.

[![APB Write Read](docs/simulation/apb_write_read.png)](docs/simulation/apb_write_read.png)

## 팀 결과

| 항목 | 결과 |
| --- | --- |
| UVM 랜덤 검증 (CPU 단독, R/I-Type 19개 명령어) | 1,000,000회 PASS, FAIL 0, Functional Coverage 100% ([로그](docs/uvm_run_summary.log)) |
| 누적합 프로그램 (1 + 2 + … + 10) | 결과 55가 APB를 거쳐 메모리에 저장됨 |

[![누적합 결과](docs/simulation/sum_final_55.png)](docs/simulation/sum_final_55.png)

CPU 구조, UVM 환경, 트러블슈팅의 자세한 내용은 [발표 자료](docs/Project_RV32I_MC.pdf)에 있습니다.

## 한계 및 개선 방향

- UVM 검증은 CPU의 R/I-Type 연산이 대상이라 APB 버스와 메모리 접근은 포함하지 않습니다. 전체 시스템 검증으로 넓힐 계획입니다.
- 읽기는 항상 32비트 단위입니다. `LB`, `LH`의 바이트 선택과 부호 확장은 구현하지 않았습니다.
- 확장 영역에 GPI, GPO 등 주변장치를 추가할 수 있습니다.

<details>
<summary><b>디렉터리 구조 / 실행 방법</b></summary>

```
RV32I_MultiCycle_APB_UVM/
├── Makefile                  # VCS 컴파일 / 실행 / Verdi
├── rtl/
│   ├── pkg/rv32i_pkg.sv      # opcode, 명령어 enum
│   ├── define.svh
│   ├── rv32i_cpu.sv          # rv32i_top, rv32i_cpu
│   ├── control_unit.sv       # Multi-Cycle FSM
│   ├── datapath.sv           # reg_file, alu, imm_extend, program_counter
│   ├── instruction_rom.sv
│   ├── apb_requester.sv      # APB Requester FSM, address_decoder, apb_mux
│   ├── apb_ram.sv            # APB Completer (BRAM)
│   ├── data_memory.sv
│   └── rom_code*.mem         # 테스트 프로그램 (Hex)
├── tb/
│   └── tb_rv32i.sv           # interface, UVM components, top testbench
└── docs/
    ├── simulation/
    ├── troubleshooting/
    └── uvm_run_summary.log
```

Synopsys VCS와 Verdi를 사용했습니다.

```bash
make run     # files.f 생성 후 VCS 컴파일
make simv    # 시뮬레이션 실행
make verdi   # 파형 확인
make clean
```

기본 ROM(`rom_code_apb_ram.mem`)은 APB 쓰기/읽기 프로그램입니다. 누적합 프로그램(`rom_code_ex1.mem`)을 APB 버스에서 실행하려면 `instruction_rom.sv`의 파일 이름을 바꾸고, 첫 명령어 `20000113`을 `10000137`, `20010113` 두 줄로 바꿔 스택을 메모리 영역으로 옮겨야 합니다.

</details>

## 개발 환경

SystemVerilog · UVM 1.2 · Synopsys VCS / Verdi · Xilinx Vivado · RISC-V RV32I
