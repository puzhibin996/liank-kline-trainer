import React, { useEffect } from 'react';
import { useDidShow, useDidHide } from '@tarojs/taro';
// 全局样式
import './app.scss';
import { initCloud } from './services/marketApi';

function App(props) {
  // 初始化微信云开发：小程序端自动使用默认环境，未开通时静默降级
  useEffect(() => {
    initCloud();
  }, []);

  // 对应 onShow
  useDidShow(() => {});

  // 对应 onHide
  useDidHide(() => {});

  return props.children;
}

export default App;
