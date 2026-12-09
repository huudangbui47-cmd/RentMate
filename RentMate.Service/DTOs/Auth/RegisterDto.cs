using System.ComponentModel.DataAnnotations;

namespace RentMate.Service.DTOs.Auth
{
    public class RegisterDto
    {
        [Required(ErrorMessage = "Vui lòng nhập họ tên.")]
        [MaxLength(100, ErrorMessage = "Họ tên tối đa 100 ký tự.")]
        public string FullName { get; set; } = string.Empty;

        [Required(ErrorMessage = "Vui lòng nhập email.")]
        [MaxLength(256, ErrorMessage = "Email tối đa 256 ký tự.")]
        [RegularExpression(@"^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)*\.[a-zA-Z]{2,}$", ErrorMessage = "Email không đúng định dạng (vd. ten@gmail.com).")]
        public string Email { get; set; } = string.Empty;

        [Required(ErrorMessage = "Vui lòng nhập số điện thoại.")]
        [RegularExpression(@"^0\d{9}$", ErrorMessage = "Số điện thoại gồm 10 chữ số, bắt đầu bằng 0.")]
        public string PhoneNumber { get; set; } = string.Empty;

        [Required(ErrorMessage = "Vui lòng nhập mật khẩu.")]
        [MinLength(6, ErrorMessage = "Mật khẩu phải có ít nhất 6 ký tự.")]
        public string Password { get; set; } = string.Empty;

        [Required(ErrorMessage = "Vui lòng nhập mã xác nhận.")]
        [RegularExpression(@"^\d{6}$", ErrorMessage = "Mã xác nhận gồm 6 chữ số.")]
        public string Code { get; set; } = string.Empty;
    }
}