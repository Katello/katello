import {
  selectAPIStatus,
  selectAPIError,
  selectAPIResponse,
} from 'foremanReact/redux/API/APISelectors';
import { STATUS } from 'foremanReact/constants';
import { hostInstallableDebsKey } from './InstallableDebsConstants';

export const selectHostInstallableDebs = (state, hostId) =>
  selectAPIResponse(state, hostInstallableDebsKey(hostId)) || {};

export const selectHostInstallableDebsStatus = (state, hostId) =>
  selectAPIStatus(state, hostInstallableDebsKey(hostId)) || STATUS.PENDING;

export const selectHostInstallableDebsError = (state, hostId) =>
  selectAPIError(state, hostInstallableDebsKey(hostId));
