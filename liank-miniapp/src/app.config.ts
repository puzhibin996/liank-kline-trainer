export default defineAppConfig({
  pages: [
    'pages/trainer/index',
    'pages/market/index',
    'pages/forum/index',
    'pages/profile/index',
    'pages/review/index'
  ],
  window: {
    backgroundTextStyle: 'light',
    navigationBarBackgroundColor: '#2b5aed',
    navigationBarTitleText: '练K · K线训练营',
    navigationBarTextStyle: 'white',
    backgroundColor: '#f5f6f7'
  },
  tabBar: {
    color: '#86909c',
    selectedColor: '#2b5aed',
    backgroundColor: '#ffffff',
    borderStyle: 'black',
    list: [
      {
        pagePath: 'pages/trainer/index',
        text: '训练',
        iconPath: 'assets/tabbar/trainer.png',
        selectedIconPath: 'assets/tabbar/trainer-selected.png'
      },
      {
        pagePath: 'pages/market/index',
        text: '行情',
        iconPath: 'assets/tabbar/market.png',
        selectedIconPath: 'assets/tabbar/market-selected.png'
      },
      {
        pagePath: 'pages/forum/index',
        text: '热点',
        iconPath: 'assets/tabbar/forum.png',
        selectedIconPath: 'assets/tabbar/forum-selected.png'
      },
      {
        pagePath: 'pages/profile/index',
        text: '我的',
        iconPath: 'assets/tabbar/profile.png',
        selectedIconPath: 'assets/tabbar/profile-selected.png'
      }
    ]
  }
})
