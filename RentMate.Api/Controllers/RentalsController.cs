using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.Api.Infrastructure.Storage;
using RentMate.Service.DTOs.Rentals;
using RentMate.Service.DTOs.Shipping;
using RentMate.Service.Interfaces;
using System.Security.Claims;

namespace RentMate.Api.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [Authorize]
    public class RentalsController : ControllerBase
    {
        private readonly IRentalService _rentalService;
        private readonly IFileStorageService _fileStorageService;

        public RentalsController(
            IRentalService rentalService,
            IFileStorageService fileStorageService)
        {
            _rentalService = rentalService;
            _fileStorageService = fileStorageService;
        }

        // POST api/rentals
        [HttpPost]
        public async Task<IActionResult> Create(
            CreateRentalDto dto)
        {
            var userId = GetUserId();

            try
            {
                var rental =
                    await _rentalService.CreateAsync(
                        dto,
                        userId);

                return CreatedAtAction(
                    nameof(GetById),
                    new { id = rental.RentalId },
                    rental);
            }
            catch (ArgumentException ex)
            {
                return BadRequest(ex.Message);
            }
            catch (InvalidOperationException ex)
            {
                return BadRequest(ex.Message);
            }
        }

        // GET api/rentals/my
        [HttpGet("my")]
        public async Task<IActionResult> GetMyRentals()
        {
            var rentals =
                await _rentalService
                    .GetMyRentalsAsync(GetUserId());

            return Ok(rentals);
        }

        // GET api/rentals/1
        [HttpGet("{id}")]
        public async Task<IActionResult> GetById(int id)
        {
            var rental =
                await _rentalService.GetByIdAsync(
                    id,
                    GetUserId());

            if (rental == null)
                return NotFound();

            return Ok(rental);
        }

        // PUT api/rentals/1/approve
        [HttpPut("{id}/approve")]
        public async Task<IActionResult> Approve(int id)
        {
            return await ExecuteAction(
                () => _rentalService.ApproveAsync(
                    id,
                    GetUserId()));
        }

        // PUT api/rentals/1/reject
        [HttpPut("{id}/reject")]
        public async Task<IActionResult> Reject(int id)
        {
            return await ExecuteAction(
                () => _rentalService.RejectAsync(
                    id,
                    GetUserId()));
        }

        // PUT api/rentals/1/pay  (người thuê trả tiền thuê + cọc bằng ví)
        [HttpPut("{id}/pay")]
        public async Task<IActionResult> Pay(int id)
        {
            return await ExecuteAction(
                () => _rentalService.PayAsync(
                    id,
                    GetUserId()));
        }

        // PUT api/rentals/1/cancel  body (không bắt buộc): { reason }
        // Người thuê từ chối nhận vì đồ khác tin đăng cũng dùng nút này (hoàn 100%)
        [HttpPut("{id}/cancel")]
        public async Task<IActionResult> Cancel(int id, [FromBody] CancelRentalDto? dto)
        {
            return await ExecuteAction(
                () => _rentalService.CancelAsync(
                    id,
                    GetUserId(),
                    dto?.Reason));
        }

        // POST api/rentals/1/shipment  body: { weightGram }  (chủ đồ gửi hàng qua GHN)
        [HttpPost("{id}/shipment")]
        public async Task<IActionResult> CreateShipment(int id, CreateShipmentDto dto)
        {
            return await ExecuteAction(
                () => _rentalService.CreateShipmentAsync(id, GetUserId(), dto.WeightGram));
        }

        // PUT api/rentals/1/switch-return-ghn  (người thuê chuyển chiều trả của đơn Meetup sang GHN)
        [HttpPut("{id}/switch-return-ghn")]
        public async Task<IActionResult> SwitchReturnToGhn(int id)
        {
            return await ExecuteAction(
                () => _rentalService.SwitchReturnToGhnAsync(id, GetUserId()));
        }

        // POST api/rentals/1/return-shipment  body: { weightGram, switchToGhn, fromAddress }
        [HttpPost("{id}/return-shipment")]
        public async Task<IActionResult> CreateReturnShipment(int id, CreateReturnShipmentDto dto)
        {
            return await ExecuteAction(
                () => _rentalService.CreateReturnShipmentAsync(id, GetUserId(), dto));
        }

        // PUT api/rentals/1/confirm-return-received  (chủ đồ xác nhận đã nhận lại đồ)
        [HttpPut("{id}/confirm-return-received")]
        public async Task<IActionResult> ConfirmReturnReceived(int id)
        {
            return await ExecuteAction(
                () => _rentalService.ConfirmReturnReceivedAsync(id, GetUserId()));
        }

        // PUT api/rentals/1/report-not-returned  body (tùy chọn): { reason }
        [HttpPut("{id}/report-not-returned")]
        public async Task<IActionResult> ReportReturnNotReceived(int id, [FromBody] CancelRentalDto? dto)
        {
            return await ExecuteAction(
                () => _rentalService.ReportReturnNotReceivedAsync(id, GetUserId(), dto?.Reason));
        }

        // POST api/rentals/1/extend  body: { newEndDate }  (người thuê xin gia hạn, tạm trừ ví vào Escrow)
        [HttpPost("{id}/extend")]
        public async Task<IActionResult> RequestExtension(int id, ExtendRentalDto dto)
        {
            return await ExecuteAction(
                () => _rentalService.RequestExtensionAsync(id, GetUserId(), dto.NewEndDate));
        }

        // PUT api/rentals/1/extend/approve  (chủ đồ đồng ý gia hạn)
        [HttpPut("{id}/extend/approve")]
        public async Task<IActionResult> ApproveExtension(int id)
        {
            return await ExecuteAction(
                () => _rentalService.ApproveExtensionAsync(id, GetUserId()));
        }

        // PUT api/rentals/1/extend/reject  (chủ đồ từ chối hoặc người thuê hủy yêu cầu gia hạn → hoàn 100%)
        [HttpPut("{id}/extend/reject")]
        public async Task<IActionResult> RejectExtension(int id)
        {
            return await ExecuteAction(
                () => _rentalService.RejectExtensionAsync(id, GetUserId()));
        }

        // PUT api/rentals/1/cancel-owner-delayed  (người thuê hủy do chủ đồ chậm giao quá 24h sau StartDate)
        [HttpPut("{id}/cancel-owner-delayed")]
        public async Task<IActionResult> CancelOwnerDelayed(int id)
        {
            return await ExecuteAction(
                () => _rentalService.CancelOwnerDelayedAsync(id, GetUserId()));
        }

        // GET api/rentals/1/shipping  (dòng thời gian giao nhận)
        [HttpGet("{id}/shipping")]
        public async Task<IActionResult> GetShipping(int id)
        {
            try
            {
                var tracking = await _rentalService.GetShippingAsync(id, GetUserId());

                return tracking == null ? NotFound() : Ok(tracking);
            }
            catch (UnauthorizedAccessException)
            {
                return Forbid();
            }
        }

        // PUT api/rentals/1/pickup  (người thuê xác nhận đã nhận đồ)
        [HttpPut("{id}/pickup")]
        public async Task<IActionResult> Pickup(int id)
        {
            return await ExecuteAction(
                () => _rentalService.PickupAsync(
                    id,
                    GetUserId()));
        }

        // PUT api/rentals/1/return
        [HttpPut("{id}/return")]
        public async Task<IActionResult> Return(int id)
        {
            return await ExecuteAction(
                () => _rentalService.ReturnAsync(
                    id,
                    GetUserId()));
        }

        // PUT api/rentals/1/complete  body (không bắt buộc): { damageAmount, damageNote }
        // Chủ đồ: damageAmount = 0 hoàn đủ cọc; > 0 chờ người thuê đồng ý/khiếu nại.
        // Người thuê: tự hoàn tất khi chủ đồ quá 3 ngày không kiểm tra.
        [HttpPut("{id}/complete")]
        public async Task<IActionResult> Complete(int id, [FromBody] CompleteRentalDto? dto)
        {
            return await ExecuteAction(
                () => _rentalService.CompleteAsync(
                    id,
                    GetUserId(),
                    dto?.DamageAmount ?? 0,
                    dto?.DamageNote));
        }

        // PUT api/rentals/1/accept-damage  (người thuê đồng ý mức bồi thường)
        [HttpPut("{id}/accept-damage")]
        public async Task<IActionResult> AcceptDamage(int id)
        {
            return await ExecuteAction(
                () => _rentalService.AcceptDamageAsync(id, GetUserId()));
        }

        // PUT api/rentals/1/dispute  body: { reason }  (người thuê khiếu nại, quản trị viên phân xử)
        [HttpPut("{id}/dispute")]
        public async Task<IActionResult> Dispute(int id, DisputeRentalDto dto)
        {
            return await ExecuteAction(
                () => _rentalService.DisputeAsync(id, GetUserId(), dto.Reason));
        }

        // POST api/rentals/1/reject-delivery  (multipart: reason, files [tùy chọn nếu đã chụp biên bản RenterReceived])
        // Người thuê từ chối nhận hàng vì giao sai món / hư hỏng sẵn → chuyển Disputed để Admin xác minh & hoàn 100%
        [HttpPost("{id}/reject-delivery")]
        [RequestSizeLimit(15 * 1024 * 1024)]
        public async Task<IActionResult> RejectDelivery(
            int id,
            [FromForm] string reason,
            [FromForm] List<IFormFile>? files)
        {
            return await ExecuteEvidenceDisputeAsync(
                files,
                urls => _rentalService.RejectDeliveryAsync(id, GetUserId(), reason, urls));
        }

        // POST api/rentals/1/report-hidden-defect  (multipart: reason, files [bắt buộc >= 1 ảnh])
        // Người thuê báo lỗi ẩn bên trong trong khung giờ vàng (InspectionWindowHours giờ đầu sau khi nhận)
        [HttpPost("{id}/report-hidden-defect")]
        [RequestSizeLimit(15 * 1024 * 1024)]
        public async Task<IActionResult> ReportHiddenDefect(
            int id,
            [FromForm] string reason,
            [FromForm] List<IFormFile>? files)
        {
            if (files == null || files.Count == 0)
                return BadRequest("Vui lòng chụp ít nhất 1 ảnh bằng chứng thể hiện lỗi ẩn bên trong món đồ.");

            return await ExecuteEvidenceDisputeAsync(
                files,
                urls => _rentalService.ReportHiddenDefectAsync(id, GetUserId(), reason, urls));
        }

        private async Task<IActionResult> ExecuteEvidenceDisputeAsync(
            List<IFormFile>? files,
            Func<List<string>, Task<bool>> action)
        {
            var fileList = files ?? new List<IFormFile>();

            if (fileList.Count > 6)
                return BadRequest("Tối đa 6 ảnh bằng chứng cho mỗi yêu cầu.");

            foreach (var file in fileList)
            {
                string? imageError = _fileStorageService.ValidateImage(file);
                if (imageError != null)
                    return BadRequest($"{file.FileName}: {imageError}");
            }

            var savedUrls = new List<string>();

            try
            {
                foreach (var file in fileList)
                {
                    savedUrls.Add(await _fileStorageService.SaveAsync(file, "uploads/disputes"));
                }

                bool ok = await action(savedUrls);
                if (!ok)
                {
                    DeleteFiles(savedUrls);
                    return NotFound();
                }

                return NoContent();
            }
            catch (UnauthorizedAccessException)
            {
                DeleteFiles(savedUrls);
                return Forbid();
            }
            catch (Exception ex) when (ex is ArgumentException or InvalidOperationException)
            {
                DeleteFiles(savedUrls);
                return BadRequest(ex.Message);
            }
        }

        private void DeleteFiles(IEnumerable<string> urls)
        {
            foreach (var url in urls)
                _fileStorageService.Delete(url);
        }

        // GET api/rentals/1/messages  (lịch sử chat trong đơn thuê giữa chủ đồ & người thuê)
        [HttpGet("{id}/messages")]
        public async Task<IActionResult> GetMessages(int id)
        {
            try
            {
                return Ok(await _rentalService.GetMessagesAsync(id, GetUserId()));
            }
            catch (ArgumentException ex)
            {
                return NotFound(ex.Message);
            }
            catch (UnauthorizedAccessException)
            {
                return Forbid();
            }
        }

        // POST api/rentals/1/messages  body: { content }
        [HttpPost("{id}/messages")]
        public async Task<IActionResult> SendMessage(int id, SendChatMessageDto dto)
        {
            try
            {
                var msg = await _rentalService.SendMessageAsync(id, GetUserId(), dto.Content);
                return Ok(msg);
            }
            catch (ArgumentException ex)
            {
                return BadRequest(ex.Message);
            }
            catch (UnauthorizedAccessException)
            {
                return Forbid();
            }
        }

        private string GetUserId()
        {
            return User.FindFirstValue(
                ClaimTypes.NameIdentifier)!;
        }

        private async Task<IActionResult> ExecuteAction(
            Func<Task<bool>> action)
        {
            try
            {
                var result = await action();

                if (!result)
                    return NotFound();

                return NoContent();
            }
            catch (UnauthorizedAccessException)
            {
                return Forbid();
            }
            catch (InvalidOperationException ex)
            {
                return BadRequest(ex.Message);
            }
        }
    }
}