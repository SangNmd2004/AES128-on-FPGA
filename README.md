# AES-128 on FPGA (Multi-Mode Implementation)

![FPGA](https://img.shields.io/badge/FPGA-Altera%20DE1-blue.svg)
![Language](https://img.shields.io/badge/Language-Verilog%20HDL-green.svg)
![Python](https://img.shields.io/badge/Test-Python%203-yellow.svg)

This repository contains the full source code and documentation for a hardware implementation of the **AES-128 Encryption Algorithm** on the **Altera DE1 FPGA Development Board**. It features a custom finite state machine (FSM), high-speed UART communication, and supports three advanced block cipher modes of operation: ECB, CBC, and GCM.

## 🌟 Key Features

- **Full AES-128 Core**: Hardware implementation of the Advanced Encryption Standard (FIPS 197) in Verilog HDL.
- **Multi-Mode Support**: 
  - **ECB (Electronic Codebook)**: The standard block cipher mode.
  - **CBC (Cipher Block Chaining)**: Advanced mode with an initialization vector and feedback loops.
  - **GCM (Galois/Counter Mode)**: State-of-the-art Authenticated Encryption with Associated Data (AEAD). Integrates a custom hardware Galois Field (GF(2^128)) multiplier (GHASH) to generate a 128-bit Authentication Tag.
- **On-the-fly Configuration**: Switch between encryption modes instantly using hardware slide switches.
- **Smart UART Protocol**: A custom 264-bit data frame protocol with header identification and error-trapping (e.g., auto-flushing upon invalid switch configurations).
- **Automated Verification**: Python testing script (`test_uart.py`) using `pyserial` and `pycryptodome` to automatically generate plaintext, send it to the FPGA, retrieve the ciphertext, and compare it against standard software crypto libraries.

## 🛠️ Hardware & Software Requirements

- **Hardware**: Altera DE1 Board (Cyclone II EP2C20F484C7), USB-to-UART Cable.
- **EDA Tool**: Intel Quartus II 13.0 Web Edition.
- **Languages**: Verilog HDL, Python 3.x.
- **Python Libraries**: `pyserial`, `pycryptodome`.

## 📁 Repository Structure

- `*.v`: Verilog source files including the AES Core (`aes_top.v`), GHASH module, UART controllers (`uart_tx.v`, `uart_rx.v`), and Top-level FSM (`de1_uart_aes_top.v`).
- `test_uart.py`: Python script for automated hardware-software verification.
- `latex/`: Source code for the comprehensive academic report (in Vietnamese).
- `*.qpf` / `*.qsf`: Quartus II Project configuration files.

## 🚀 How to Run

1. **Synthesize & Program**: 
   - Open `aes128.qpf` in Quartus II.
   - Compile the design.
   - Program the generated `.sof` file into the Altera DE1 board.
2. **Setup Hardware**:
   - Connect the UART cable to the DE1's RS-232 port.
   - Use the `SW[2:0]` switches to select the desired encryption mode.
3. **Run Verification**:
   - Install dependencies: `pip install pyserial pycryptodome`
   - Run the script: `python test_uart.py`
   - The script will automatically send test vectors and report matching status.

## 👨‍💻 Author

**Nguyen Minh Sang**  
Hanoi University of Science and Technology (HUST)  
School of Electrical and Electronic Engineering  
*Course: Project Design II (ET4010)*
