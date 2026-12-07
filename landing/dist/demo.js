const form = document.querySelector('#preview-form');
const labelInput = document.querySelector('#label');
const numberInput = document.querySelector('#number');
const preview = document.querySelector('#preview');
const phone = document.querySelector('.phone');
const initials = document.querySelector('#initials');
const caller = document.querySelector('#caller');
const callerNumber = document.querySelector('#caller-number');
const options = document.querySelector('.call-options');
const status = document.querySelector('.screen-status');
const feedback = document.querySelector('#feedback');

form.addEventListener('submit', (event) => {
  event.preventDefault();
  const label = labelInput.value.trim();
  const number = numberInput.value.trim();
  const normalized = number.replace(/[ ().-]/g, '');

  labelInput.setCustomValidity(label ? '' : 'Enter a caller label.');
  numberInput.setCustomValidity(/^\+[1-9][0-9]{1,14}$/.test(normalized)
    ? ''
    : 'Enter a number starting with + and a country code.');
  if (!form.reportValidity()) return;

  caller.textContent = label;
  callerNumber.textContent = number;
  initials.textContent = label.split(/\s+/).slice(0, 2).map((word) => Array.from(word)[0]).join('').toLocaleUpperCase();
  options.hidden = false;
  status.hidden = true;
  feedback.textContent = 'Previewing an incoming call from ' + label + '.';
  phone.classList.remove('playing');
  requestAnimationFrame(() => requestAnimationFrame(() => phone.classList.add('playing')));

  if (window.matchMedia('(max-width: 760px)').matches) {
    preview.scrollIntoView({ block: 'center' });
  }
});

for (const input of [labelInput, numberInput]) {
  input.addEventListener('input', () => input.setCustomValidity(''));
}

function finishCall(message) {
  options.hidden = true;
  status.textContent = message;
  status.hidden = false;
  feedback.textContent = message;
  form.querySelector('button').focus({ preventScroll: true });
}

document.querySelector('.decline').addEventListener('click', () => finishCall('Simulated call declined.'));
document.querySelector('.answer').addEventListener('click', () => finishCall('Simulated call answered.'));
