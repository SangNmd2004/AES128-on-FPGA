import serial
import time
import binascii
from Crypto.Cipher import AES

# ==========================================
# Cấu hình Khóa và IV khớp với phần cứng FPGA
# ==========================================
AES_KEY = bytes.fromhex("2b7e151628aed2a6abf7158809cf4f3c")
GCM_IV  = bytes.fromhex("9313225df88406e555909c5aff5269aa")
CBC_IV  = GCM_IV + bytes.fromhex("00000000")

# ==========================================
# Cấu hình Cổng COM (Hãy sửa lại cho đúng với máy tính của bạn)
# ==========================================
COM_PORT = 'COM8' 
BAUD_RATE = 115200

# Plaintext mẫu (16 bytes = 128-bit)
# Ví dụ: "Thử nghiệm AES!!"
plaintext = b"Thu nghiem AES!!"
if len(plaintext) < 16:
    plaintext = plaintext.ljust(16, b'\0')
elif len(plaintext) > 16:
    plaintext = plaintext[:16]

print(f"[*] Plaintext (Hex): {binascii.hexlify(plaintext).decode('utf-8')}")
print(f"[*] Plaintext (TXT): {plaintext.decode('utf-8', errors='ignore')}")

try:
    print(f"[*] Mở cổng {COM_PORT}...")
    ser = serial.Serial(COM_PORT, BAUD_RATE)
    time.sleep(1) # Chờ cổng COM ổn định
    ser.reset_input_buffer() # Xóa sạch bộ đệm trước khi gửi để tránh rác
    
    # Gửi 16 bytes xuống mạch FPGA
    print("[*] Đang gửi dữ liệu xuống FPGA...")
    ser.write(plaintext)
    
    # Kỹ thuật đọc thông minh (Tự động nhận diện chế độ):
    # Vì mạch FPGA delay 2 giây giữa mỗi block dữ liệu LED, ta set timeout = 4s cho mỗi byte.
    # Nếu sau 4 giây mà không nhận được thêm byte nào -> Mạch đã gửi xong!
    print(f"[*] Đang chờ FPGA phản hồi (Tự động nhận diện chiều dài)...")
    ser.timeout = 4 
    
    ciphertext = bytearray()
    while True:
        b = ser.read(1)
        if not b:
            break # Hết thời gian chờ 4s -> Đã nhận xong
        ciphertext += b
        if len(ciphertext) == 1 and ciphertext[0] == 0xEE:
            ser.timeout = 0.5
            ser.read(100) # Đọc nốt và vứt bỏ các byte 0xEE dư thừa (nếu có)
            break # Phát hiện cờ lỗi từ FPGA
        if len(ciphertext) >= 33:
            break # Đã nhận đủ mức tối đa (1 Header + 32 Data = 33 bytes)
            
    if len(ciphertext) == 0:
        print("[-] LỖI: Không nhận được dữ liệu nào từ FPGA!")
    elif ciphertext[0] == 0xEE:
        print("\n[-] LỖI TỪ FPGA: Bạn đang KHÔNG BẬT công tắc nào, hoặc BẬT QUÁ NHIỀU công tắc!")
        print("[-] HƯỚNG DẪN: Hãy gạt đúng 1 công tắc (cho đến khi LED trên board hiện 0000) rồi chạy lại script.\n")
    else:
        mode = ciphertext[0]
        data = bytes(ciphertext[1:])
        
        if mode == 1:
            print("[+] THÀNH CÔNG (Chế độ ECB - Giao thức phần cứng)!")
            hw_cipher = data
            print(f"    - HW Ciphertext: {binascii.hexlify(hw_cipher).decode('utf-8').upper()}")
            
            # Software Verification
            cipher = AES.new(AES_KEY, AES.MODE_ECB)
            sw_cipher = cipher.encrypt(plaintext)
            if hw_cipher == sw_cipher:
                print("    -> [VERIFIED] Kết quả phần cứng khớp 100% với phần mềm (PyCryptodome)!")
            else:
                print(f"    -> [FAILED] Kết quả mong đợi : {binascii.hexlify(sw_cipher).decode('utf-8').upper()}")
                
        elif mode == 2:
            print("[+] THÀNH CÔNG (Chế độ CBC - Giao thức phần cứng)!")
            hw_cipher = data
            print(f"    - HW Ciphertext: {binascii.hexlify(hw_cipher).decode('utf-8').upper()}")
            
            # Software Verification
            cipher = AES.new(AES_KEY, AES.MODE_CBC, iv=CBC_IV)
            sw_cipher = cipher.encrypt(plaintext)
            if hw_cipher == sw_cipher:
                print("    -> [VERIFIED] Kết quả phần cứng khớp 100% với phần mềm (PyCryptodome)!")
            else:
                print(f"    -> [FAILED] Kết quả mong đợi : {binascii.hexlify(sw_cipher).decode('utf-8').upper()}")
                
        elif mode == 3:
            print("[+] THÀNH CÔNG (Chế độ GCM - Giao thức phần cứng)!")
            hw_cipher = data[:16]
            hw_tag = data[16:32] if len(data) >= 32 else b''
            print(f"    - HW Ciphertext: {binascii.hexlify(hw_cipher).decode('utf-8').upper()}")
            print(f"    - HW Auth Tag  : {binascii.hexlify(hw_tag).decode('utf-8').upper()}")
            
            # Software Verification
            cipher = AES.new(AES_KEY, AES.MODE_GCM, nonce=GCM_IV)
            sw_cipher, sw_tag = cipher.encrypt_and_digest(plaintext)
            
            match_cipher = (hw_cipher == sw_cipher)
            match_tag = (hw_tag == sw_tag)
            
            if match_cipher and match_tag:
                print("    -> [VERIFIED] Ciphertext VÀ Auth Tag phần cứng khớp 100% với phần mềm!")
            else:
                print("    -> [FAILED] Kết quả KHÔNG khớp!")
                print(f"       Mong đợi Cipher: {binascii.hexlify(sw_cipher).decode('utf-8').upper()}")
                print(f"       Mong đợi Tag   : {binascii.hexlify(sw_tag).decode('utf-8').upper()}")
                
        else:
            print(f"[-] LỖI: Header chế độ không hợp lệ (Mã: {mode})")
            print(f"[-] Dữ liệu thô nhận được: {binascii.hexlify(ciphertext).decode('utf-8').upper()}")
            
    ser.close()
except serial.SerialException as e:
    print(f"[-] KHÔNG THỂ MỞ CỔNG {COM_PORT}. Vui lòng kiểm tra lại Device Manager.")
    print(f"Chi tiết lỗi: {e}")
