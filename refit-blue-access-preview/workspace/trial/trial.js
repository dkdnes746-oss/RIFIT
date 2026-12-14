const entry = new URLSearchParams(location.search).get('entry');
if (entry === 'login' || entry === 'signup') {
  document.getElementById('sample-title').textContent = '업무 공간 선택';
  if (entry === 'signup') {
    document.getElementById('return-to-signup').hidden = false;
  }
}
