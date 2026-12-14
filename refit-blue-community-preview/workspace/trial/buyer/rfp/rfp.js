const form = document.getElementById('rfp-form');
const result = document.getElementById('rfp-result');
const fields = [form.elements.title, form.elements.scope];

for (const field of fields) {
  field.addEventListener('input', () => field.setCustomValidity(''));
}
form.addEventListener('submit', event => {
  event.preventDefault();
  for (const field of fields) {
    field.setCustomValidity(field.value.trim() ? '' : '내용을 입력해 주세요.');
  }
  if (!form.reportValidity()) return;

  document.getElementById('result-name').textContent = fields[0].value.trim();
  document.getElementById('result-scope').textContent = fields[1].value.trim();
  form.hidden = true;
  result.hidden = false;
  document.getElementById('rfp-result-title').focus();
});

document.getElementById('edit-rfp').addEventListener('click', () => {
  result.hidden = true;
  form.hidden = false;
  fields[0].focus();
});

document.getElementById('register').disabled = false;
