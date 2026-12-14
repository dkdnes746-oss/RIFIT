const entry = new URLSearchParams(location.search).get('entry');
if (entry === 'login' || entry === 'signup') {
  document.getElementById('sample-title').textContent = '업무 공간 선택';
  if (entry === 'signup') {
    const back = document.querySelector('.back-link');
    back.href = '../#/signup';
    back.lastElementChild.textContent = '회원가입으로 돌아가기';
  }
}
